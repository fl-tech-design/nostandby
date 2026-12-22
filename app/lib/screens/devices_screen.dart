import 'dart:io';

import 'package:flutter/material.dart';

import '../api_client.dart';
import '../device.dart';
import '../device_finder.dart';
import '../device_qr.dart';
import '../device_store.dart';
import '../discovery.dart';
import 'device_detail_screen.dart';
import 'device_qr_screen.dart';
import 'qr_scan_screen.dart';

/// Startseite: alle Steckdosen als Liste (auch wenn nur eine existiert).
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({
    super.key,
    required this.store,
    required this.onChanged,
    required this.onSync,
  });

  final DeviceStore store;

  /// Nach jeder Änderung aufrufen, damit die Hülle neu baut.
  final VoidCallback onChanged;

  /// Discovery + Adress-Abgleich (Heilung) – liefert die Funde zurück.
  final Future<FinderResult?> Function() onSync;

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  bool _busy = false;

  DeviceStore get _store => widget.store;

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  Future<void> _select(NoStandbyDevice device) async {
    await _store.setActive(device.id);
    _changed();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DeviceDetailScreen(
          deviceId: device.id,
          readDevice: _readDevice,
          bezeichnung: _bezeichnung,
          onDeviceChanged: (NoStandbyDevice changed) async {
            await _store.update(changed);
            _changed();
          },
          onRemove: () async {
            await _store.remove(device.id);
            _changed();
          },
          onShowQr: _showQr,
          onDiscover: _discoverActive,
        ),
      ),
    );
    if (mounted) _changed();
  }

  NoStandbyDevice _readDevice(String id) {
    for (final NoStandbyDevice device in _store.devices) {
      if (device.id == id) return device;
    }
    return const NoStandbyDevice(
      id: '',
      name: '',
      host: NoStandbyDevice.setupHost,
      token: '',
    );
  }

  /// Eindeutige Bezeichnung, falls zwei Geräte gleich heißen
  String _bezeichnung(NoStandbyDevice device) {
    final int same = _store.devices
        .where((NoStandbyDevice d) => d.label == device.label)
        .length;
    return same > 1 ? '${device.label} (${device.shortHost})' : device.label;
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
  /// Sucht das aktive Gerät per Discovery; holt fehlende Token nach.
  Future<String?> _discoverActive() async {
    final NoStandbyDevice? active = _store.active;
    if (active == null) return null;

    setState(() => _busy = true);
    try {
      final List<DiscoveredDevice> found = await Discovery.search();
      final FinderResult result =
          await DeviceFinder().sync(devices: _store.devices, found: found);
      for (final NoStandbyDevice device in result.devices) {
        await _store.update(device);
      }
      _changed();

      var current = _readDevice(active.id);
      if (!current.hasToken) {
        try {
          final String? token = await ApiClient(current.host).pair();
          if (token != null && token.isNotEmpty) {
            current = current.copyWith(token: token);
            await _store.update(current);
            _changed();
          }
        } on Exception {
          // kein Pairing-Fenster offen -> Token später eintragen
        }
      }
      return current.host;
    } on Exception {
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sync() async {
    setState(() => _busy = true);
    try {
      final FinderResult? result = await widget.onSync();
      if (!mounted) return;
      if (result == null || result.foundNothing) {
        _snack('Keine Steckdose gefunden – ist das Handy im gleichen WLAN?');
        _changed();
        return;
      }
      _changed();
      if (result.healed.isNotEmpty) {
        _snack('Adresse aktualisiert: ${result.healed.join(', ')}');
      }
      if (result.unmatched.isNotEmpty) {
        await _offerNewDevices(result.unmatched);
      } else if (result.healed.isEmpty) {
        _snack('Alle Steckdosen sind schon in der Liste.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Neue Funde anbieten: Token per Pairing holen, dann Gerät anlegen.
  Future<void> _offerNewDevices(List<DiscoveredDevice> candidates) async {
    final bool? add = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(candidates.length == 1
            ? 'Neue Steckdose gefunden'
            : '${candidates.length} neue Steckdosen gefunden'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (final DiscoveredDevice candidate in candidates)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${candidate.ip} · Firmware ${candidate.firmware}'),
              ),
            const SizedBox(height: 8),
            const Text(
              'Zum Koppeln an der Steckdose 5 s Taster 4 halten. Ohne offenes '
              'Pairing-Fenster wird die Steckdose ohne Token angelegt.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Später'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hinzufügen'),
          ),
        ],
      ),
    );
    if (add != true || !mounted) return;

    for (final DiscoveredDevice candidate in candidates) {
      String token = '';
      try {
        final String? paired = await ApiClient(candidate.baseUrl).pair();
        if (paired != null) token = paired;
      } on Exception {
        // kein Pairing-Fenster -> ohne Token anlegen
      }
      await _store.add(
        NoStandbyDevice(
          id: NoStandbyDevice.newId(),
          name: 'Steckdose ${_store.devices.length + 1}',
          host: candidate.baseUrl,
          token: token,
        ),
      );
    }
    _changed();
    _snack('${candidates.length} Steckdose(n) hinzugefügt.');
  }
  /// Fügt ein Gerät hinzu; fragt bei Duplikaten nach.
  Future<bool> _addDevice(NoStandbyDevice device) async {
    final NoStandbyDevice? duplicate = _store.findDuplicate(
      host: device.host,
      token: device.token,
    );
    if (duplicate != null) {
      final bool? replace = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('Gerät schon vorhanden'),
          content: Text(
            '"${_bezeichnung(duplicate)}" hat bereits '
            '${duplicate.host == device.host ? 'diese Adresse' : 'diesen Token'}.\n\n'
            'Ersetzen? Der bestehende Eintrag wird überschrieben.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Ersetzen'),
            ),
          ],
        ),
      );
      if (replace != true) return false;
      await _store.update(duplicate.copyWith(
        host: device.host,
        token: device.token.isEmpty ? duplicate.token : device.token,
      ));
      await _store.setActive(duplicate.id);
    } else {
      await _store.add(device);
    }
    _changed();
    return true;
  }

  Future<void> _qrScan() async {
    final Object? raw = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => const QrScanScreen(mode: QrScanMode.device),
      ),
    );
    if (raw is! String || !mounted) return;

    final NoStandbyDevice? device = DeviceQr.parse(raw);
    if (device == null) {
      _snack('Das ist kein Steckdosen-QR-Code.');
      return;
    }
    if (await _addDevice(device)) {
      _snack('"${device.label}" hinzugefügt.');
    }
  }

  Future<void> _manualAdd() async {
    final NoStandbyDevice? device = await showDialog<NoStandbyDevice>(
      context: context,
      builder: (BuildContext context) => const _DeviceDialog(),
    );
    if (device == null || !mounted) return;
    if (await _addDevice(device)) {
      _snack('"${device.label}" hinzugefügt.');
    }
  }

  Future<void> _showAddSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.search),
              title: const Text('Im Netz suchen'),
              subtitle: const Text('Discovery – aktualisiert auch Adressen'),
              onTap: () {
                Navigator.pop(context);
                _sync();
              },
            ),
            if (Platform.isAndroid)
              ListTile(
                leading: const Icon(Icons.qr_code_scanner),
                title: const Text('QR-Code scannen'),
                subtitle: const Text('Von einem anderen Handy übernehmen'),
                onTap: () {
                  Navigator.pop(context);
                  _qrScan();
                },
              ),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Von Hand eintragen'),
              subtitle: const Text('Adresse und API-Token eingeben'),
              onTap: () {
                Navigator.pop(context);
                _manualAdd();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showQr(NoStandbyDevice device) async {
    if (!device.hasToken) {
      _snack('Erst koppeln – ohne Token gibt es nichts weiterzugeben.');
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DeviceQrScreen(device: device),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final List<NoStandbyDevice> devices = _store.devices;
    final String activeId = _store.activeId;

    return Scaffold(
      body: devices.isEmpty ? _buildEmpty(context) : _buildList(devices, activeId),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _showAddSheet,
        icon: const Icon(Icons.add),
        label: const Text('Steckdose'),
      ),
    );
  }

  Widget _buildList(List<NoStandbyDevice> devices, String activeId) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        for (final NoStandbyDevice device in devices)
          _DeviceCard(
            device: device,
            title: _bezeichnung(device),
            active: device.id == activeId,
            onTap: () => _select(device),
            onEdit: () async {
              final NoStandbyDevice? changed =
                  await showDialog<NoStandbyDevice>(
                context: context,
                builder: (BuildContext context) => _DeviceDialog(device: device),
              );
              if (changed == null) return;
              await _store.update(changed);
              _changed();
            },
            onShowQr: () => _showQr(device),
            onDelete: () async {
              final bool? confirmed = await showDialog<bool>(
                context: context,
                builder: (BuildContext context) => AlertDialog(
                  title: const Text('Steckdose entfernen?'),
                  content: Text(
                    '"${_bezeichnung(device)}" wird nur aus der App entfernt. '
                    'Am Gerät ändert sich nichts.',
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Abbrechen'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Entfernen'),
                    ),
                  ],
                ),
              );
              if (confirmed != true) return;
              await _store.remove(device.id);
              _changed();
            },
          ),
        const SizedBox(height: 8),
        Text(
          'Antippen öffnet die Steuerung. Über „＋" kommen weitere Steckdosen '
          'dazu – per Suche, QR-Code oder von Hand.',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.power_off, size: 56, color: scheme.outline),
            const SizedBox(height: 12),
            const Text('Noch keine Steckdose',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              'Steckdose einschalten und im gleichen WLAN suchen – oder den '
              'QR-Code von einem anderen Handy scannen.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _sync,
              icon: const Icon(Icons.search),
              label: const Text('Steckdose suchen'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.title,
    required this.active,
    required this.onTap,
    required this.onEdit,
    required this.onShowQr,
    required this.onDelete,
  });

  final NoStandbyDevice device;
  final String title;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onShowQr;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      color: active ? scheme.secondaryContainer : null,
      child: ListTile(
        onTap: onTap,
        leading: Icon(
          device.isUnconfigured ? Icons.wifi_tethering : Icons.power,
          color: device.isUnconfigured ? Colors.orange : scheme.primary,
        ),
        title: Text(title),
        subtitle: Text(
          device.isUnconfigured
              ? 'Noch nicht eingerichtet · ${device.shortHost}'
              : device.shortHost,
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'Gerät',
          onSelected: (String value) {
            switch (value) {
              case 'qr':
                onShowQr();
              case 'edit':
                onEdit();
              case 'delete':
                onDelete();
            }
          },
          itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
            const PopupMenuItem<String>(
              value: 'qr',
              child: Text('QR-Code zeigen'),
            ),
            const PopupMenuItem<String>(
              value: 'edit',
              child: Text('Bearbeiten'),
            ),
            const PopupMenuItem<String>(
              value: 'delete',
              child: Text('Entfernen'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog zum Anlegen/Bearbeiten: Name, Adresse, Token.
class _DeviceDialog extends StatefulWidget {
  const _DeviceDialog({this.device});

  final NoStandbyDevice? device;

  @override
  State<_DeviceDialog> createState() => _DeviceDialogState();
}

class _DeviceDialogState extends State<_DeviceDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.device?.name ?? '');
  late final TextEditingController _host =
      TextEditingController(text: widget.device?.shortHost ?? '');
  late final TextEditingController _token =
      TextEditingController(text: widget.device?.token ?? '');
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    _token.dispose();
    super.dispose();
  }

  void _save() {
    final String host = NoStandbyDevice.normalizeHost(_host.text);
    if (host.isEmpty) {
      setState(() => _error = 'Bitte eine Adresse eingeben.');
      return;
    }
    final NoStandbyDevice? base = widget.device;
    final NoStandbyDevice result = base == null
        ? NoStandbyDevice(
            id: NoStandbyDevice.newId(),
            name: _name.text.trim(),
            host: host,
            token: _token.text.trim(),
          )
        : base.copyWith(
            name: _name.text.trim(),
            host: host,
            token: _token.text.trim(),
          );
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final bool isNew = widget.device == null;

    return AlertDialog(
      title: Text(isNew ? 'Steckdose hinzufügen' : 'Steckdose bearbeiten'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name',
                helperText: 'z. B. Wohnzimmer',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _host,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Adresse',
                helperText: 'z. B. 192.168.1.225 oder 192.168.4.1',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _token,
              decoration: const InputDecoration(
                labelText: 'API-Token',
                helperText: 'Beim Koppeln automatisch – oder QR scannen',
              ),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _save, child: const Text('Speichern')),
      ],
    );
  }
}
