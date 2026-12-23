import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Token fehlt oder ist falsch (HTTP 401)
class TokenException extends ApiException {
  TokenException() : super('Token fehlt oder ist falsch');
}

/// Firmware 0.1.5+ speichert Standby-/Betriebsschwelle je Steckdose.
/// Ältere Firmware ignoriert `socket` in `/api/config` und würde beim
/// Speichern **alle drei** Steckdosen ändern – deshalb vorher prüfen.
bool supportsSocketThresholds(String firmware) {
  final List<String> parts = firmware.split('.');
  if (parts.length < 3) return false;

  final List<int?> numbers = parts.map(int.tryParse).toList();
  if (numbers.any((int? n) => n == null)) return false;

  final int major = numbers[0]!;
  final int minor = numbers[1]!;
  final int patch = numbers[2]!;

  if (major != 0) return true;
  if (minor != 1) return minor > 1;
  return patch >= 5;
}

/// HTTP-Client für die NoStandby-Firmware (/api/*).
class ApiClient {
  ApiClient(this.baseUrl, {this.token = ''});

  final String baseUrl;
  final String token;

  static const Duration _timeout = Duration(seconds: 6);

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Map<String, String> get _headers => <String, String>{
        'Content-Type': 'application/json',
        if (token.isNotEmpty) 'X-Token': token,
      };

  Future<Map<String, dynamic>> _get(String path) async {
    final response = await http.get(_uri(path), headers: _headers).timeout(_timeout);
    return _decode(response);
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final response = await http
        .post(_uri(path), headers: _headers, body: jsonEncode(body))
        .timeout(_timeout);
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    if (response.body.isEmpty) {
      if (response.statusCode >= 400) {
        throw ApiException('HTTP ${response.statusCode}');
      }
      return <String, dynamic>{};
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Ungültige Antwort vom Gerät');
    }

    if (response.statusCode == 401) {
      throw TokenException();
    }
    if (response.statusCode >= 400 || data['ok'] == false) {
      throw ApiException((data['error'] as String?) ?? 'HTTP ${response.statusCode}');
    }
    return data;
  }

  /// Holt das API-Token – funktioniert nur im Setup-WLAN (eigener AP).
  Future<String?> pair() async {
    final data = await _get('/api/pair');
    return data['token'] as String?;
  }

  Future<DeviceStatus> status() async => DeviceStatus.fromJson(await _get('/api/status'));

  Future<Map<String, dynamic>> info() => _get('/api/info');

  Future<void> setSocket(int id, bool on) => _post('/api/socket/$id', {'on': on});

  Future<void> setConfig({int? standbyMa, int? onMa, int? timeoutSeconds}) {
    final body = <String, dynamic>{};
    if (standbyMa != null) body['standby_ma'] = standbyMa;
    if (onMa != null) body['on_ma'] = onMa;
    if (timeoutSeconds != null) body['timeout_s'] = timeoutSeconds;
    return _post('/api/config', body);
  }

  /// Setzt Standby-/Betriebsschwelle einer einzelnen Steckdose
  /// (Firmware >= 0.1.5). Ohne [id] würden alle Steckdosen geändert –
  /// deshalb ist die ID hier Pflicht.
  Future<void> setSocketConfig(int id, {int? standbyMa, int? onMa}) {
    final body = <String, dynamic>{'socket': id};
    if (standbyMa != null) body['standby_ma'] = standbyMa;
    if (onMa != null) body['on_ma'] = onMa;
    return _post('/api/config', body);
  }

  Future<double> calibrate(int id, {double? amps, double? watts}) async {
    final body = <String, dynamic>{'socket': id};
    if (amps != null) body['amps'] = amps;
    if (watts != null) body['watts'] = watts;
    final data = await _post('/api/calibrate', body);
    return (data['counts_per_amp'] as num?)?.toDouble() ?? 0;
  }

  Future<List<WifiNetwork>> scan() async {
    final data = await _get('/api/scan');
    final list = data['networks'] as List<dynamic>? ?? const [];
    return list
        .map((dynamic e) => WifiNetwork.fromJson(e as Map<String, dynamic>))
        .where((WifiNetwork n) => n.ssid.isNotEmpty)
        .toList();
  }

  Future<void> setWifi(String ssid, String pass) =>
      _post('/api/wifi', {'ssid': ssid, 'pass': pass});

  Future<void> resetWifi() => _post('/api/reset', const <String, dynamic>{});
}
