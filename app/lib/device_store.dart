import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'device.dart';

/// Speichert die Geräteliste in `shared_preferences` (JSON) und übernimmt
/// einmalig die bis App 0.3.x benutzten Einzelwerte (Host + Token).
class DeviceStore {
  DeviceStore._(this._prefs, this._devices, this._activeId);

  static const String devicesKey = 'nostandby_devices';
  static const String activeKey = 'nostandby_active';
  static const String legacyHostKey = 'nostandby_host';
  static const String legacyTokenKey = 'nostandby_token';

  final SharedPreferences _prefs;
  final List<NoStandbyDevice> _devices;
  String _activeId;

  /// Lädt die Liste; migriert bei Bedarf die alten Einzelwerte.
  static Future<DeviceStore> load(SharedPreferences prefs) async {
    final List<NoStandbyDevice> devices = <NoStandbyDevice>[];
    final String? raw = prefs.getString(devicesKey);
    bool migrated = false;

    if (raw != null) {
      devices.addAll(decodeList(raw));
    } else {
      final NoStandbyDevice? legacy = _migrateLegacy(prefs);
      if (legacy != null) {
        devices.add(legacy);
        migrated = true;
      }
    }

    String activeId = prefs.getString(activeKey) ?? '';
    if (devices.isEmpty) {
      activeId = '';
    } else if (!devices.any((NoStandbyDevice d) => d.id == activeId)) {
      activeId = devices.first.id;
    }

    final DeviceStore store = DeviceStore._(prefs, devices, activeId);
    if (migrated) {
      await store.save();
      await prefs.remove(legacyHostKey);
      await prefs.remove(legacyTokenKey);
    }
    return store;
  }

  /// JSON -> Liste; kaputte Daten ergeben eine leere Liste (kein Absturz).
  static List<NoStandbyDevice> decodeList(String raw) {
    try {
      final dynamic data = jsonDecode(raw);
      if (data is! List) return <NoStandbyDevice>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(NoStandbyDevice.fromJson)
          .where((NoStandbyDevice d) => d.host.isNotEmpty)
          .toList();
    } on FormatException {
      return <NoStandbyDevice>[];
    }
  }

  static NoStandbyDevice? _migrateLegacy(SharedPreferences prefs) {
    final String? host = prefs.getString(legacyHostKey);
    if (host == null) return null;
    final String normalized = NoStandbyDevice.normalizeHost(host);
    if (normalized.isEmpty) return null;
    final String token = (prefs.getString(legacyTokenKey) ?? '').trim();
    return NoStandbyDevice(
      id: NoStandbyDevice.newId(),
      name: 'Steckdose 1',
      host: normalized,
      token: token,
    );
  }

  List<NoStandbyDevice> get devices =>
      List<NoStandbyDevice>.unmodifiable(_devices);

  String get activeId => _activeId;

  bool get isEmpty => _devices.isEmpty;

  NoStandbyDevice? get active {
    for (final NoStandbyDevice device in _devices) {
      if (device.id == _activeId) return device;
    }
    return null;
  }

  /// Sucht ein Gerät mit gleicher Adresse oder gleichem Token (Duplikat).
  ///
  /// Ein doppelter Token entsteht real durch geklonte Firmware oder eine
  /// kopierte `config.json` – dann antworten zwei Geräte auf denselben Token.
  NoStandbyDevice? findDuplicate({
    required String host,
    required String token,
    String? ignoreId,
  }) {
    final String normalized = NoStandbyDevice.normalizeHost(host);
    final String cleanToken = token.trim();
    for (final NoStandbyDevice device in _devices) {
      if (ignoreId != null && device.id == ignoreId) continue;
      if (normalized.isNotEmpty && device.host == normalized) return device;
      if (cleanToken.isNotEmpty && device.token == cleanToken) return device;
    }
    return null;
  }

  Future<NoStandbyDevice> add(NoStandbyDevice device) async {
    _devices.add(device);
    _activeId = device.id;
    await save();
    return device;
  }

  Future<void> update(NoStandbyDevice device) async {
    final int index =
        _devices.indexWhere((NoStandbyDevice d) => d.id == device.id);
    if (index >= 0) {
      _devices[index] = device;
    } else {
      _devices.add(device);
    }
    if (_activeId.isEmpty) _activeId = device.id;
    await save();
  }

  Future<void> remove(String id) async {
    _devices.removeWhere((NoStandbyDevice d) => d.id == id);
    if (_activeId == id) {
      _activeId = _devices.isEmpty ? '' : _devices.first.id;
    }
    await save();
  }

  Future<void> setActive(String id) async {
    if (!_devices.any((NoStandbyDevice d) => d.id == id)) return;
    _activeId = id;
    await save();
  }

  /// Stellt sicher, dass ein aktives Gerät existiert – nur für den Fall, dass
  /// im Setup-Modus (192.168.4.1) Adresse oder Token gespeichert werden sollen.
  Future<NoStandbyDevice> ensureDevice() async {
    final NoStandbyDevice? current = active;
    if (current != null) return current;
    return add(
      NoStandbyDevice(
        id: NoStandbyDevice.newId(),
        name: 'Steckdose 1',
        host: NoStandbyDevice.setupHost,
        token: '',
      ),
    );
  }

  /// Entfernt Platzhalter aus früheren Versionen: Einträge mit Setup-Adresse
  /// (192.168.4.1) **und ohne Token** sind nie eine gekoppelte Steckdose
  /// gewesen. Ein echtes Gerät im Setup-Modus behält seinen Token, wird also
  /// nicht angetastet.
  ///
  /// Rückgabe: Anzahl der entfernten Einträge.
  Future<int> removePlaceholders() async {
    final int before = _devices.length;
    _devices.removeWhere((NoStandbyDevice d) => d.isUnconfigured);
    if (_devices.length == before) return 0;

    if (_devices.isEmpty) {
      _activeId = '';
    } else if (!_devices.any((NoStandbyDevice d) => d.id == _activeId)) {
      _activeId = _devices.first.id;
    }
    await save();
    return before - _devices.length;
  }

  Future<void> save() async {
    final String raw = jsonEncode(
      _devices.map((NoStandbyDevice d) => d.toJson()).toList(),
    );
    await _prefs.setString(devicesKey, raw);
    await _prefs.setString(activeKey, _activeId);
  }
}
