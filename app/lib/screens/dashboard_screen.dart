import 'dart:async';

import 'package:flutter/material.dart';

import '../api_client.dart';
import '../models.dart';
import '../widgets/sparkline.dart';

/// Übersicht der drei Steckdosen mit Live-Werten
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.client,
    required this.host,
    required this.token,
    required this.onEditHost,
    required this.onDiscover,
    required this.onToken,
  });

  final ApiClient client;
  final String host;
  final String token;
  final VoidCallback onEditHost;
  final Future<String?> Function() onDiscover;
  final Future<void> Function(String token) onToken;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DeviceStatus? _status;
  String? _error;

  /// Gerät läuft im Setup-Modus: dort ist kein Token nötig, also kein
  /// Token-Fehler anzeigen (nur Hinweis auf den Reiter WLAN).
  bool _setupMode = false;
  bool _busy = false;
  bool _discovering = false;
  Timer? _timer;

  /// Verlauf der letzten 30 s (15 Punkte bei 2-s-Polling) je Steckdose
  final Map<int, List<double>> _history = <int, List<double>>{};
  static const int _historyPoints = 15;

  Future<void> _editToken() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('API-Token'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Token',
            helperText: 'In der App auf dem ersten Handy: Einstellungen → API-Token',
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty) {
      await widget.onToken(result);
      await _refresh();
    }
  }

  Future<void> _discover() async {
    setState(() => _discovering = true);
    final url = await widget.onDiscover();
    if (!mounted) return;
    setState(() => _discovering = false);

    if (url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kein Gerät gefunden – ist das Handy im gleichen WLAN wie die Steckdose?'),
        ),
      );
    } else {
      await _refresh();
    }
  }

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final status = await widget.client.status();
      if (!mounted) return;
      setState(() {
        _status = status;
        _error = null;
        _setupMode = false;
        for (final socket in status.sockets) {
          final history = _history.putIfAbsent(socket.id, () => <double>[]);
          history.add(socket.milliAmps);
          if (history.length > _historyPoints) history.removeAt(0);
        }
      });

      // Ohne gespeichertes Token: jetzt holen. Der Status-Call klappt ohne
      // Token nur, solange das Pairing-Fenster offen ist (Taster 4, 5 s).
      if (widget.token.isEmpty) {
        await _tryPair();
      }
    } on TokenException {
      // Im Setup-Modus ist kein Token noetig (Pairing ist dort offen) ->
      // ruhiger Hinweis statt Token-Fehler.
      if (_setupMode) return;
      if (await _isSetupMode()) {
        if (!mounted) return;
        setState(() {
          _setupMode = true;
          _error = null;
        });
        return;
      }

      // Kein gueltiges Token: Pairing versuchen. Klappt, solange das
      // Pairing-Fenster offen ist (Taster 4 fuenf Sekunden halten).
      final token = await _tryPair();
      if (!mounted) return;
      if (token != null) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        await _refresh();
      } else {
        setState(() => _error =
            'Token fehlt oder ist falsch – an der Steckdose 5 s Taster 4 halten');
      }
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  /// Fragt ohne Token ab, ob das Gerät im Setup-Modus laeuft (/api/info ist frei).
  Future<bool> _isSetupMode() async {
    try {
      final info = await ApiClient(widget.client.baseUrl).info();
      return (info['mode'] as String?) == 'setup';
    } on Exception {
      return false;
    }
  }

  /// Versucht das Token per /api/pair zu holen (nur mit offenem Fenster).
  Future<String?> _tryPair() async {
    try {
      final token = await ApiClient(widget.client.baseUrl).pair();
      if (token == null || token.isEmpty) return null;
      await widget.onToken(token);
      return token;
    } on Exception {
      return null;
    }
  }

  Future<void> _toggle(SocketStatus socket) async {
    setState(() => _busy = true);
    try {
      await widget.client.setSocket(socket.id, !socket.relay);
      await _refresh();
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Schalten fehlgeschlagen: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Ändert Standby- und Betriebsschwelle dieser einen Steckdose (Hysterese).
  /// Firmware 0.1.5+ speichert die Werte je Steckdose.
  Future<void> _editThresholds(SocketStatus socket) async {
    if (!supportsSocketThresholds(_status?.firmware ?? '')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Dafür braucht die Steckdose Firmware 0.1.5 oder neuer. Die '
            'aktuelle Firmware würde beim Speichern ALLE drei Steckdosen ändern.',
          ),
        ),
      );
      return;
    }

    final standbyController =
        TextEditingController(text: socket.standbyMilliAmps.toString());
    final onController = TextEditingController(text: socket.onMilliAmps.toString());

    final save = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text('Steckdose ${socket.id}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: standbyController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Standby-Schwelle (mA)',
                helperText: 'darunter gilt das Gerät als im Standby',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: onController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Betriebs-Schwelle (mA)',
                helperText: 'darüber läuft es wieder an',
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );

    if (save != true || !mounted) return;

    final standby = int.tryParse(standbyController.text.trim());
    final on = int.tryParse(onController.text.trim());

    if (standby == null || on == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte ganze Zahlen in mA eingeben')),
      );
      return;
    }
    if (on <= standby) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Die Betriebs-Schwelle muss über der Standby-Schwelle liegen'),
        ),
      );
      return;
    }

    setState(() => _busy = true);
    try {
      await widget.client.setSocketConfig(socket.id, standbyMa: standby, onMa: on);
      await _refresh();
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Speichern fehlgeschlagen: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_setupMode) return _buildSetupModeCard();

    final status = _status;

    if (status == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (_error != null) _buildErrorCard(),
          if (status != null) ...<Widget>[
            _buildDeviceCard(status),
            const SizedBox(height: 12),
            ...status.sockets.map((SocketStatus s) => _buildSocketCard(s)),
          ],
        ],
      ),
    );
  }

  /// Ruhiger Hinweis, solange das Gerät im Setup-Modus läuft:
  /// dort ist kein Token nötig, die Einrichtung läuft über den Reiter WLAN.
  Widget _buildSetupModeCard() {
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          color: scheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Setup-Modus aktiv',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text(
                  'Das Gerät ist im Einrichtungs-Modus (WLAN "NoStandby-Setup"). '
                  'Hier gibt es noch nichts zu schalten und es wird kein Token '
                  'gebraucht. Bitte im Reiter WLAN einrichten: QR-Code vom Router '
                  'scannen oder SSID/Passwort eingeben, dann "Speichern & Neustart".',
                ),
                const SizedBox(height: 8),
                Text(
                  'Adresse: ${widget.host}',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorCard() {
    // Token-Fehler (HTTP 401) und Verbindungsfehler brauchen unterschiedliche
    // Hinweise: im Setup-Modus ist "nicht erreichbar" normal.
    final bool tokenError = (_error ?? '').contains('Token');

    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              tokenError
                  ? 'Token fehlt oder ist falsch'
                  : 'Keine Verbindung zu ${widget.host}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(_error ?? ''),
            const SizedBox(height: 8),
            if (tokenError) ...<Widget>[
              const Text(
                'Token holen: an der Steckdose 5 s Taster 4 halten, dann '
                '"Gerät suchen" tippen – Adresse und Token werden automatisch übernommen.',
              ),
            ] else ...<Widget>[
              const Text(
                'Gerät nicht erreichbar. Ist es im Setup-Modus (nach '
                '"Netzwerk entfernen")? Dann im Reiter WLAN das Handy mit dem '
                'WLAN "NoStandby-Setup" verbinden (Passwort: nostandby) und '
                'dort weiterarbeiten.',
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                FilledButton.icon(
                  onPressed: _discovering ? null : _discover,
                  icon: const Icon(Icons.search),
                  label: Text(_discovering ? 'Suche ...' : 'Gerät suchen'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: widget.onEditHost,
                  child: const Text('Adresse'),
                ),
                if (tokenError) ...<Widget>[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _editToken,
                    child: const Text('Token'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceCard(DeviceStatus status) {
    return Card(
      child: ListTile(
        leading: Icon(
          status.isSetupMode ? Icons.wifi_tethering : Icons.wifi,
          color: status.isSetupMode ? Colors.orange : null,
        ),
        title: Text(status.isSetupMode ? 'Setup-Modus aktiv' : 'Verbunden'),
        subtitle: Text(
          'IP ${status.ip}'
          '${status.rssi != 0 ? ' · ${status.rssi} dBm' : ''}'
          '\nAbschaltung nach ${status.timeoutSeconds} s Standby',
        ),
        isThreeLine: true,
        trailing: Text(
          'Steckdose\nv${status.firmware}',
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: 11),
        ),
      ),
    );
  }

  Widget _buildSocketCard(SocketStatus socket) {
    final scheme = Theme.of(context).colorScheme;
    final active = socket.relay;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.power, color: active ? scheme.primary : scheme.outline),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Steckdose ${socket.id}',
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                Switch(
                  value: active,
                  onChanged: _busy ? null : (_) => _toggle(socket),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(socket.stateLabel),
            Text(
              socket.reasonLabel,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            if (socket.saturated)
              Text(
                'Messbereich überschritten – Last über ~6 A',
                style: TextStyle(color: scheme.error),
              )
            else
              Text('${socket.milliAmps.toStringAsFixed(0)} mA · '
                  '${socket.watts.toStringAsFixed(1)} W'),
            if (socket.leftSeconds > 0)
              Text(
                'Abschaltung in ${socket.leftSeconds} s',
                style: TextStyle(color: scheme.tertiary),
              ),
            const SizedBox(height: 8),
            if ((_history[socket.id]?.length ?? 0) > 1) ...<Widget>[
              Sparkline(values: _history[socket.id]!),
              Text(
                'Verlauf 30 s (mA)',
                style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 4),
            InkWell(
              onTap: _busy ? null : () => _editThresholds(socket),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.tune, size: 16, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Standby < ${socket.standbyMilliAmps} mA · '
                        'Betrieb > ${socket.onMilliAmps} mA',
                        style:
                            TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ),
                    Icon(Icons.edit, size: 16, color: scheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
