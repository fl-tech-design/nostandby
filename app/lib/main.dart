import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'discovery.dart';
import 'screens/dashboard_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/setup_screen.dart';

/// IP des Geräts im Setup-Modus (eigener Access Point)
const String kSetupHost = 'http://192.168.4.1';
const String kHostKey = 'nostandby_host';
const String kTokenKey = 'nostandby_token';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final host = prefs.getString(kHostKey) ?? kSetupHost;
  final token = prefs.getString(kTokenKey) ?? '';
  final info = await PackageInfo.fromPlatform();
  runApp(NoStandbyApp(
    initialHost: host,
    initialToken: token,
    appVersion: info.version,
  ));
}

class NoStandbyApp extends StatefulWidget {
  const NoStandbyApp({
    super.key,
    required this.initialHost,
    required this.initialToken,
    required this.appVersion,
  });

  final String initialHost;
  final String initialToken;
  final String appVersion;

  @override
  State<NoStandbyApp> createState() => _NoStandbyAppState();
}

class _NoStandbyAppState extends State<NoStandbyApp> {
  late String _host;
  late String _token;

  @override
  void initState() {
    super.initState();
    _host = widget.initialHost;
    _token = widget.initialToken;
  }

  Future<void> _changeHost(String host) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kHostKey, host);
    setState(() => _host = host);
  }

  Future<void> _changeToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kTokenKey, token);
    setState(() => _token = token);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NoStandby',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2D7D46),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: HomeShell(
        host: _host,
        token: _token,
        appVersion: widget.appVersion,
        onHostChanged: _changeHost,
        onTokenChanged: _changeToken,
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.host,
    required this.token,
    required this.appVersion,
    required this.onHostChanged,
    required this.onTokenChanged,
  });

  final String host;
  final String token;
  final String appVersion;
  final Future<void> Function(String host) onHostChanged;
  final Future<void> Function(String token) onTokenChanged;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  ApiClient get _client => ApiClient(widget.host, token: widget.token);

  /// Sucht die Steckdose per UDP-Broadcast und setzt die Adresse.
  /// Rückgabe: gefundene URL oder null.
  Future<String?> _discover() async {
    final devices = await Discovery.search();
    if (devices.isEmpty) return null;
    final url = devices.first.baseUrl;
    await widget.onHostChanged(url);

    // Token holen, falls noch keins vorhanden (klappt nur im Setup-WLAN)
    if (widget.token.isEmpty) {
      try {
        final token = await ApiClient(url).pair();
        if (token != null && token.isNotEmpty) {
          await widget.onTokenChanged(token);
        }
      } on Exception {
        // kein Setup-Modus -> Token muss manuell eingegeben werden
      }
    }
    return url;
  }

  Future<void> _editHost() async {
    final controller = TextEditingController(text: widget.host);
    final result = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Geräteadresse'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'z. B. http://192.168.4.1',
            helperText: 'Setup-Modus: 192.168.4.1',
          ),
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

    if (result != null && result.isNotEmpty) {
      var host = result;
      if (!host.startsWith('http')) host = 'http://$host';
      await widget.onHostChanged(host);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DashboardScreen(
        client: _client,
        host: widget.host,
        token: widget.token,
        onEditHost: _editHost,
        onDiscover: _discover,
        onToken: widget.onTokenChanged,
      ),
      SetupScreen(
        client: _client,
        onDiscover: _discover,
        onToken: widget.onTokenChanged,
        onUseSetupHost: () => widget.onHostChanged(kSetupHost),
      ),
      SettingsScreen(client: _client, token: widget.token, appVersion: widget.appVersion),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(switch (_index) {
          1 => 'WLAN einrichten',
          2 => 'Einstellungen',
          _ => 'NoStandby',
        }),
        actions: <Widget>[
          IconButton(
            onPressed: _editHost,
            icon: const Icon(Icons.settings_ethernet),
            tooltip: 'Geräteadresse (${widget.host})',
          ),
        ],
      ),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int value) => setState(() => _index = value),
        destinations: const <NavigationDestination>[
          NavigationDestination(icon: Icon(Icons.power), label: 'Steckdosen'),
          NavigationDestination(icon: Icon(Icons.wifi), label: 'WLAN'),
          NavigationDestination(icon: Icon(Icons.tune), label: 'Einstellungen'),
        ],
      ),
    );
  }
}
