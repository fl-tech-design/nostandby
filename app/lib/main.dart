import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'device.dart';
import 'device_finder.dart';
import 'device_store.dart';
import 'discovery.dart';
import 'screens/device_qr_screen.dart';
import 'screens/devices_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/setup_screen.dart';

/// Adresse des Geräts im Setup-Modus (eigener Access Point)
const String kSetupHost = NoStandbyDevice.setupHost;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final store = await DeviceStore.load(prefs);
  // Platzhalter aus früheren Versionen (192.168.4.1 ohne Token) aufräumen.
  // Eine frische Installation startet leer und zeigt "Steckdose suchen".
  await store.removePlaceholders();
  final info = await PackageInfo.fromPlatform();
  runApp(NoStandbyApp(store: store, appVersion: info.version));
}

class NoStandbyApp extends StatefulWidget {
  const NoStandbyApp({
    super.key,
    required this.store,
    required this.appVersion,
  });

  final DeviceStore store;
  final String appVersion;

  @override
  State<NoStandbyApp> createState() => _NoStandbyAppState();
}

class _NoStandbyAppState extends State<NoStandbyApp> {
  void _storeChanged() => setState(() {});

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
        store: widget.store,
        appVersion: widget.appVersion,
        onStoreChanged: _storeChanged,
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.store,
    required this.appVersion,
    required this.onStoreChanged,
  });

  final DeviceStore store;
  final String appVersion;
  final VoidCallback onStoreChanged;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  bool _discovering = false;

  DeviceStore get _store => widget.store;

  NoStandbyDevice? get _active => _store.active;

  ApiClient get _client => ApiClient(
        _active?.host ?? kSetupHost,
        token: _active?.token ?? '',
      );

  Future<void> _setActiveToken(String token) async {
    // Ohne Gerät (frische Installation im Setup-Modus): jetzt anlegen
    final NoStandbyDevice active = _active ?? await _store.ensureDevice();
    await _store.update(active.copyWith(token: token.trim()));
    widget.onStoreChanged();
  }

  Future<void> _setActiveHost(String host) async {
    final NoStandbyDevice active = _active ?? await _store.ensureDevice();
    await _store.update(
      active.copyWith(host: NoStandbyDevice.normalizeHost(host)),
    );
    widget.onStoreChanged();
  }

  /// Discovery + Zuordnung; korrigiert geänderte Adressen (Token-Abgleich).
  Future<FinderResult?> _syncDevices() async {
    try {
      final List<DiscoveredDevice> found = await Discovery.search();
      final FinderResult result =
          await DeviceFinder().sync(devices: _store.devices, found: found);

      for (final NoStandbyDevice device in result.devices) {
        for (final NoStandbyDevice old in _store.devices) {
          if (old.id == device.id && old.host != device.host) {
            await _store.update(device);
          }
        }
      }
      if (result.healed.isNotEmpty) widget.onStoreChanged();
      return result;
    } on Exception {
      return null;
    }
  }

  /// Sucht das aktive Gerät, holt fehlende Token (Pairing-Fenster).
  Future<String?> _discover() async {
    setState(() => _discovering = true);
    try {
      final FinderResult? result = await _syncDevices();
      if (result == null) return null;

      NoStandbyDevice? active = _active;
      if (active == null) return null;

      if (!active.hasToken) {
        try {
          final String? token = await ApiClient(active.host).pair();
          if (token != null && token.isNotEmpty) {
            await _store.update(active.copyWith(token: token));
            widget.onStoreChanged();
            active = _active;
          }
        } on Exception {
          // kein Setup-Modus / kein Pairing-Fenster
        }
      }
      return active?.host;
    } finally {
      if (mounted) setState(() => _discovering = false);
    }
  }

  Future<void> _showQr(NoStandbyDevice device) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DeviceQrScreen(device: device),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final NoStandbyDevice active = _active ??
        const NoStandbyDevice(
          id: '',
          name: '',
          host: kSetupHost,
          token: '',
        );

    final List<Widget> pages = <Widget>[
      DevicesScreen(
        store: _store,
        onChanged: widget.onStoreChanged,
        onSync: _syncDevices,
      ),
      SetupScreen(
        client: _client,
        onDiscover: _discover,
        onToken: _setActiveToken,
        onUseSetupHost: () => _setActiveHost(kSetupHost),
      ),
      SettingsScreen(
        client: _client,
        device: active,
        appVersion: widget.appVersion,
        onShowQr: _showQr,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(switch (_index) {
          1 => 'WLAN einrichten',
          2 => 'Einstellungen',
          _ => 'NoStandby',
        }),
        actions: <Widget>[
          if (_discovering)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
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
