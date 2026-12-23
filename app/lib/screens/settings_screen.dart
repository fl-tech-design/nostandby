import 'package:flutter/material.dart';

import '../api_client.dart';
import '../device.dart';
import '../models.dart';

/// Schwellen, Timer und Kalibrierung
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.client,
    required this.device,
    this.appVersion = '?',
    this.onShowQr,
  });

  final ApiClient client;
  final NoStandbyDevice device;
  final String appVersion;

  /// Zeigt den QR-Code dieses Geräts (zum Teilen mit einem zweiten Handy)
  final Future<void> Function(NoStandbyDevice device)? onShowQr;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _standbyController = TextEditingController();
  final TextEditingController _onController = TextEditingController();
  final TextEditingController _timeoutController = TextEditingController();
  final TextEditingController _wattsController = TextEditingController(text: '60');

  DeviceStatus? _status;
  int _calibrateSocket = 1;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _standbyController.dispose();
    _onController.dispose();
    _timeoutController.dispose();
    _wattsController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Token, Adresse oder Gerät neu -> Einstellungen neu laden
    if (oldWidget.device.id != widget.device.id ||
        oldWidget.device.token != widget.device.token ||
        oldWidget.client.baseUrl != widget.client.baseUrl) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final status = await widget.client.status();
      if (!mounted) return;
      setState(() {
        _status = status;
        _standbyController.text = status.standbyMilliAmps.toString();
        _onController.text = status.onMilliAmps.toString();
        _timeoutController.text = status.timeoutSeconds.toString();
        _message = null;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _message = 'Gerät nicht erreichbar: $e');
    }
  }

  Future<void> _saveConfig() async {
    final standby = int.tryParse(_standbyController.text);
    final on = int.tryParse(_onController.text);
    final timeout = int.tryParse(_timeoutController.text);

    if (standby == null || on == null || timeout == null) {
      setState(() => _message = 'Bitte nur Zahlen eingeben.');
      return;
    }
    if (on <= standby) {
      setState(() => _message = 'Der Betriebswert muss über dem Standby-Wert liegen.');
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.client.setConfig(
        standbyMa: standby,
        onMa: on,
        timeoutSeconds: timeout,
      );
      if (!mounted) return;
      setState(() => _message = 'Einstellungen gespeichert.');
      await _load();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _message = 'Speichern fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  Future<void> _calibrate() async {
    final watts = double.tryParse(_wattsController.text.replaceAll(',', '.'));
    if (watts == null || watts <= 0) {
      setState(() => _message = 'Bitte die Leistung der Referenzlast in Watt eingeben.');
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final cpa = await widget.client.calibrate(_calibrateSocket, watts: watts);
      if (!mounted) return;
      setState(() => _message =
          'Steckdose $_calibrateSocket kalibriert: $cpa Counts pro Ampere.');
      await _load();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _message =
          'Kalibrierung fehlgeschlagen: $e (ist die Last eingeschaltet?)');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Standby-Erkennung (alle Steckdosen)',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(
                  'Unter dem Standby-Wert gilt das Gerät als im Standby, '
                  'über dem Betriebswert als eingeschaltet (Hysterese). '
                  'Diese beiden Werte gelten für ALLE drei Steckdosen – '
                  'eigene Werte je Steckdose: Reiter „Steckdosen", Zeile '
                  '„Standby … / Betrieb …" antippen.',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _standbyController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Standby-Schwelle (mA)',
                    helperText: 'Standard 25 mA ≈ 5,7 W',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _onController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Betriebs-Schwelle (mA)',
                    helperText: 'Standard 60 mA ≈ 13,8 W',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _timeoutController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Abschaltung nach (Sekunden)',
                    helperText: 'Standard 120 s',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _saveConfig,
                  icon: const Icon(Icons.save),
                  label: const Text('Speichern'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Kalibrierung',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(
                  'Bekannte Last an die gewählte Steckdose anschließen, '
                  'einschalten, Leistung eintragen und kalibrieren.',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _calibrateSocket,
                  decoration: const InputDecoration(labelText: 'Steckdose'),
                  items: const <DropdownMenuItem<int>>[
                    DropdownMenuItem<int>(value: 1, child: Text('Steckdose 1')),
                    DropdownMenuItem<int>(value: 2, child: Text('Steckdose 2')),
                    DropdownMenuItem<int>(value: 3, child: Text('Steckdose 3')),
                  ],
                  onChanged: (int? value) =>
                      setState(() => _calibrateSocket = value ?? 1),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _wattsController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Leistung der Referenzlast (W)',
                    helperText: 'z. B. 60 bei einer Glühlampe',
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _calibrate,
                  icon: const Icon(Icons.straighten),
                  label: const Text('Kalibrieren'),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Versionen',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text('App (dieses Handy)'),
                    Text('v${widget.appVersion}'),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text('Steckdose (Firmware)'),
                    Text(_status == null ? '–' : 'v${_status!.firmware}'),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Aktualisieren'),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('API-Token · ${widget.device.label}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(
                  'Wird bei jeder Anfrage mitgeschickt. Zum Koppeln eines '
                  'weiteren Handys den QR-Code zeigen oder den Token dort '
                  'eintragen.',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  widget.device.token.isEmpty
                      ? '(noch keins – im Setup-WLAN holen oder QR scannen)'
                      : widget.device.token,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                ),
                const SizedBox(height: 8),
                Text(
                  'Adresse: ${widget.device.shortHost}',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                if (widget.onShowQr != null) ...<Widget>[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: widget.device.hasToken
                        ? () => widget.onShowQr!(widget.device)
                        : null,
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('QR-Code zeigen'),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_status != null) ...<Widget>[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('Aktuelle Messwerte',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ..._status!.sockets.map(
                    (SocketStatus s) => Text(
                      'Steckdose ${s.id}: ${s.milliAmps.toStringAsFixed(0)} mA · '
                      '${s.watts.toStringAsFixed(1)} W · Rohwert ${s.raw} · '
                      'Nullpunkt ${s.offset}'
                      '${s.saturated ? ' · Messbereich überschritten' : ''}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(),
          ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_message!),
          ),
      ],
    );
  }
}
