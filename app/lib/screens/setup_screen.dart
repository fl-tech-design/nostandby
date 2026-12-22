import 'dart:io';

import 'package:flutter/material.dart';

import '../api_client.dart';
import '../models.dart';
import '../wifi_qr.dart';
import 'qr_scan_screen.dart';

/// WLAN einrichten: Gerät im Setup-Modus suchen, Netz wählen, speichern
class SetupScreen extends StatefulWidget {
  const SetupScreen({
    super.key,
    required this.client,
    required this.onDiscover,
    required this.onToken,
    required this.onUseSetupHost,
  });

  final ApiClient client;

  /// Sucht die Steckdose im Heimnetz (UDP-Broadcast) und setzt die Adresse
  final Future<String?> Function() onDiscover;

  /// Speichert das API-Token (Pairing im Setup-WLAN)
  final Future<void> Function(String token) onToken;

  /// Setzt die Geräteadresse auf den Setup-Modus (http://192.168.4.1) zurück
  final Future<void> Function() onUseSetupHost;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  /// Suchversuche nach dem Speichern (Android braucht Zeit für den WLAN-Wechsel)
  static const int _discoverAttempts = 4;
  static const Duration _discoverPause = Duration(seconds: 5);

  final TextEditingController _ssidController = TextEditingController();
  final TextEditingController _passController = TextEditingController();

  List<WifiNetwork> _networks = const <WifiNetwork>[];
  Map<String, dynamic>? _info;
  String? _message;

  /// Hinweis nach "Netzwerk entfernen": Gerät ist im Setup-Modus
  String? _setupHint;
  bool _loading = false;
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  @override
  void dispose() {
    _ssidController.dispose();
    _passController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SetupScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Adresse hat sich geändert (z.B. nach "Gerät suchen") -> Info neu laden
    if (oldWidget.client.baseUrl != widget.client.baseUrl) {
      _loadInfo();
    }
  }

  Future<void> _loadInfo() async {
    try {
      final info = await widget.client.info();
      if (!mounted) return;
      setState(() {
        _info = info;
        _message = null;
        // Gerät wieder erreichbar -> Setup-Hinweis nicht mehr nötig
        _setupHint = null;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        // Während des Setup-Hinweises ist "nicht erreichbar" normal
        if (_setupHint == null) _message = 'Gerät nicht erreichbar: $e';
      });
    }
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final networks = await widget.client.scan();
      if (!mounted) return;
      setState(() => _networks = networks);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _message = 'Scan fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
  /// Öffnet die Kamera und übernimmt SSID/Passwort aus dem Router-QR-Code.
  /// Es wird nur gefüllt – gespeichert wird erst über "Speichern & Neustart".
  Future<void> _scanQr() async {
    final String? raw = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const QrScanScreen(),
      ),
    );
    if (raw == null || !mounted) return;

    final WifiCredentials? credentials = WifiQr.parse(raw);
    if (credentials == null) return;

    setState(() {
      _ssidController.text = credentials.ssid;
      _passController.text = credentials.password;
      _message = credentials.hidden
          ? 'Aus QR-Code übernommen: "${credentials.ssid}" (verstecktes Netz). '
              'Bitte prüfen und speichern.'
          : 'Aus QR-Code übernommen: "${credentials.ssid}". '
              'Bitte prüfen und speichern.';
    });
  }

  Future<void> _save() async {
    final ssid = _ssidController.text.trim();
    if (ssid.isEmpty) {
      setState(() => _message = 'Bitte eine SSID eingeben oder aus der Liste wählen.');
      return;
    }

    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      // Token holen, solange wir noch im Setup-WLAN sind
      try {
        final token = await widget.client.pair();
        if (token != null && token.isNotEmpty) await widget.onToken(token);
      } on Exception {
        // Pairing nicht möglich -> Token später manuell eintragen
      }

      await widget.client.setWifi(ssid, _passController.text);
      if (!mounted) return;
      setState(() => _message =
          'Gespeichert! Gerät startet neu und verbindet sich mit "$ssid". '
          'Handy wechselt gleich zurück ins Heimnetz ...');

      // ESP rebootet, das Handy fällt zurück ins Heimnetz, dann suchen.
      // Mehrere Versuche: Android braucht manchmal länger als 9 s für den
      // Wechsel zurück ins Heimnetz.
      await Future<void>.delayed(const Duration(seconds: 9));
      if (!mounted) return;
      setState(() => _message = 'Suche Gerät im Heimnetz ...');

      String? url;
      for (int attempt = 1; attempt <= _discoverAttempts && url == null; attempt++) {
        if (attempt > 1) {
          await Future<void>.delayed(_discoverPause);
          if (!mounted) return;
        }
        url = await widget.onDiscover();
      }
      if (!mounted) return;
      setState(() {
        _message = url == null
            ? 'Gerät gespeichert, aber im Heimnetz nicht gefunden. '
                'Handy im Heimnetz? Dann in der App auf "Gerät suchen" tippen.'
            : 'Verbunden! Die Steckdose ist jetzt unter $url erreichbar.';
        _loading = false;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _message = 'Speichern fehlgeschlagen: $e';
        _loading = false;
      });
    }
  }

  /// Sicherheitsabfrage vor dem Löschen der WLAN-Zugangsdaten.
  Future<bool> _confirmReset() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Netzwerk entfernen?'),
        content: const Text(
          'Die gespeicherten WLAN-Zugangsdaten (SSID und Passwort) werden auf '
          'der Steckdose gelöscht. Das Gerät startet danach im Setup-Modus '
          '(WLAN "NoStandby-Setup"). Das API-Token bleibt erhalten.',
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
    return confirmed ?? false;
  }

  /// Löscht SSID und Passwort auf dem Gerät ("Netzwerk entfernen") und stellt
  /// die App-Adresse auf den Setup-Modus (http://192.168.4.1) zurück.
  Future<void> _reset() async {
    if (!await _confirmReset()) return;
    if (!mounted) return;

    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      await widget.client.resetWifi();
      // Gerät bootet in den Setup-AP -> App auf Standard-Adresse zurücksetzen
      await widget.onUseSetupHost();
      if (!mounted) return;
      setState(() {
        // Anzeige leeren: die Zugangsdaten existieren auf dem Gerät nicht mehr
        _ssidController.clear();
        _passController.clear();
        _networks = const <WifiNetwork>[];
        _info = null;
        _setupHint =
            'Netzwerk entfernt. Das Gerät ist jetzt im Setup-Modus: WLAN '
            '"NoStandby-Setup" (Passwort: nostandby), Adresse '
            'http://192.168.4.1. Bitte das Handy mit diesem WLAN verbinden.';
        _message = null;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _message = 'Netzwerk entfernen fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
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
                const Text('1. Mit dem Gerät verbinden',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(
                  'WLAN "NoStandby-Setup" (Passwort: nostandby) auswählen.\n'
                  'Das Gerät ist dann unter http://192.168.4.1 erreichbar.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                if (_setupHint != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _setupHint!,
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                if (_info != null)
                  Text(
                    'Modus: ${_info!['mode']} · IP: ${_info!['ip']} · '
                    'Firmware ${_info!['fw']}',
                    style: const TextStyle(fontSize: 12),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _loadInfo,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Status erneut prüfen'),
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
                const Text('2. Heimnetz auswählen',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _ssidController,
                        decoration: const InputDecoration(labelText: 'SSID'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: _loading ? null : _scan,
                      child: const Text('Suchen'),
                    ),
                  ],
                ),
                if (Platform.isAndroid) ...<Widget>[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _loading ? null : _scanQr,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('QR-Code vom Router scannen'),
                    ),
                  ),
                  Text(
                    'Übernimmt WLAN-Name und Passwort aus dem QR-Code des '
                    'Routers (Aufkleber oder Router-App).',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: 8),
                if (_networks.isNotEmpty)
                  SizedBox(
                    height: 160,
                    child: ListView.builder(
                      itemCount: _networks.length,
                      itemBuilder: (BuildContext context, int index) {
                        final network = _networks[index];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            network.encrypted ? Icons.lock : Icons.lock_open,
                            size: 18,
                          ),
                          title: Text(network.ssid),
                          subtitle: Text('${network.rssi} dBm'),
                          onTap: () =>
                              setState(() => _ssidController.text = network.ssid),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: _passController,
                  obscureText: !_showPassword,
                  decoration: InputDecoration(
                    labelText: 'Passwort',
                    suffixIcon: IconButton(
                      icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                      tooltip: _showPassword ? 'Passwort verbergen' : 'Passwort anzeigen',
                      onPressed: () => setState(() => _showPassword = !_showPassword),
                    ),
                  ),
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
                const Text('3. Speichern',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _loading ? null : _save,
                        icon: const Icon(Icons.save),
                        label: const Text('Speichern & Neustart'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: _loading ? null : _reset,
                      child: const Text('Netzwerk entfernen'),
                    ),
                  ],
                ),
                if (_loading)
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
            ),
          ),
        ),
      ],
    );
  }
}
