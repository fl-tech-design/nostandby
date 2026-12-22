import 'package:flutter/material.dart';

import '../api_client.dart';
import '../device.dart';
import 'dashboard_screen.dart';

/// Steuerung einer einzelnen Steckdose (mit Geräte-Menü).
class DeviceDetailScreen extends StatefulWidget {
  const DeviceDetailScreen({
    super.key,
    required this.deviceId,
    required this.readDevice,
    required this.bezeichnung,
    required this.onDeviceChanged,
    required this.onRemove,
    required this.onShowQr,
    required this.onDiscover,
  });

  final String deviceId;

  /// Liest den aktuellen Stand aus der Geräteliste
  final NoStandbyDevice Function(String id) readDevice;

  /// Eindeutige Bezeichnung (bei doppelten Namen mit Adresse)
  final String Function(NoStandbyDevice device) bezeichnung;

  /// Speichert das Gerät in der Liste
  final Future<void> Function(NoStandbyDevice device) onDeviceChanged;

  /// Entfernt das Gerät aus der Liste
  final Future<void> Function() onRemove;

  final Future<void> Function(NoStandbyDevice device) onShowQr;

  /// Discovery + Adressabgleich (vom Startbildschirm)
  final Future<String?> Function() onDiscover;

  @override
  State<DeviceDetailScreen> createState() => _DeviceDetailScreenState();
}

class _DeviceDetailScreenState extends State<DeviceDetailScreen> {
  late NoStandbyDevice _device = widget.readDevice(widget.deviceId);

  ApiClient get _client => ApiClient(_device.host, token: _device.token);

  Future<void> _save(NoStandbyDevice device) async {
    setState(() => _device = device);
    await widget.onDeviceChanged(device);
  }

  Future<String?> _textDialog({
    required String title,
    required String label,
    required String helper,
    required String initial,
    TextInputType? keyboardType,
  }) async {
    final TextEditingController controller = TextEditingController(text: initial);
    final String? value = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: InputDecoration(labelText: label, helperText: helper),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _editName() async {
    final String? name = await _textDialog(
      title: 'Name der Steckdose',
      label: 'Name',
      helper: 'z. B. Wohnzimmer',
      initial: _device.name,
    );
    if (name == null || !mounted) return;
    await _save(_device.copyWith(name: name));
  }

  Future<void> _editHost() async {
    final String? host = await _textDialog(
      title: 'Geräteadresse',
      label: 'Adresse',
      helper: 'Setup-Modus: 192.168.4.1',
      initial: _device.shortHost,
      keyboardType: TextInputType.url,
    );
    if (host == null || !mounted || host.isEmpty) return;
    final String normalized = NoStandbyDevice.normalizeHost(host);
    if (normalized.isEmpty) return;
    await _save(_device.copyWith(host: normalized));
  }

  Future<void> _editToken() async {
    final String? token = await _textDialog(
      title: 'API-Token',
      label: 'Token',
      helper: 'Einstellungen → API-Token oder QR-Code scannen',
      initial: _device.token,
    );
    if (token == null || !mounted) return;
    await _save(_device.copyWith(token: token));
  }

  Future<void> _remove() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Steckdose entfernen?'),
        content: Text(
          '"${widget.bezeichnung(_device)}" wird nur aus der App entfernt. '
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
    if (confirmed != true || !mounted) return;
    await widget.onRemove();
    if (mounted) Navigator.of(context).pop();
  }

  Future<String?> _discover() async {
    final String? url = await widget.onDiscover();
    if (!mounted) return url;
    // Liste wurde im Hintergrund aktualisiert -> aktuellen Stand übernehmen
    setState(() => _device = widget.readDevice(widget.deviceId));
    return url;
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.bezeichnung(_device)),
        actions: <Widget>[
          IconButton(
            tooltip: 'QR-Code zeigen',
            onPressed: _device.hasToken ? () => widget.onShowQr(_device) : null,
            icon: const Icon(Icons.qr_code_2),
          ),
          PopupMenuButton<String>(
            tooltip: 'Steckdose',
            onSelected: (String value) {
              switch (value) {
                case 'name':
                  _editName();
                case 'host':
                  _editHost();
                case 'token':
                  _editToken();
                case 'remove':
                  _remove();
              }
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'name',
                child: Text('Umbenennen'),
              ),
              const PopupMenuItem<String>(
                value: 'host',
                child: Text('Adresse ändern'),
              ),
              const PopupMenuItem<String>(
                value: 'token',
                child: Text('Token ändern'),
              ),
              const PopupMenuItem<String>(
                value: 'remove',
                child: Text('Entfernen'),
              ),
            ],
          ),
        ],
      ),
      body: DashboardScreen(
        client: _client,
        host: _device.host,
        token: _device.token,
        onEditHost: _editHost,
        onDiscover: _discover,
        onToken: (String token) async {
          await _save(_device.copyWith(token: token));
        },
      ),
    );
  }
}