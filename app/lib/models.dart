// Datenmodelle für die NoStandby-API
class SocketStatus {
  const SocketStatus({
    required this.id,
    required this.relay,
    required this.state,
    required this.reason,
    required this.leftSeconds,
    required this.milliAmps,
    required this.watts,
    required this.standbyMilliAmps,
    required this.onMilliAmps,
    required this.raw,
    required this.offset,
    required this.countsPerAmp,
    required this.saturated,
  });

  final int id;
  final bool relay;
  final String state;
  final String reason;
  final int leftSeconds;
  final double milliAmps;
  final double watts;

  /// Standby-Schwelle dieser Steckdose (Firmware ≥ 0.1.5 liefert sie je
  /// Steckdose; ältere Firmware nur global – dann greift der Fallback).
  final int standbyMilliAmps;

  /// Betriebs-Schwelle dieser Steckdose (Hysterese).
  final int onMilliAmps;
  final int raw;
  final int offset;
  final double countsPerAmp;
  final bool saturated;

  factory SocketStatus.fromJson(
    Map<String, dynamic> json, {
    int standbyFallback = 0,
    int onFallback = 0,
  }) {
    return SocketStatus(
      id: (json['id'] as num?)?.toInt() ?? 0,
      relay: json['relay'] as bool? ?? false,
      state: json['state'] as String? ?? 'off',
      reason: json['reason'] as String? ?? '',
      leftSeconds: (json['left_s'] as num?)?.toInt() ?? 0,
      milliAmps: (json['ma'] as num?)?.toDouble() ?? 0,
      watts: (json['w'] as num?)?.toDouble() ?? 0,
      standbyMilliAmps: (json['standby_ma'] as num?)?.toInt() ?? standbyFallback,
      onMilliAmps: (json['on_ma'] as num?)?.toInt() ?? onFallback,
      raw: (json['raw'] as num?)?.toInt() ?? 0,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
      countsPerAmp: (json['cpa'] as num?)?.toDouble() ?? 0,
      saturated: json['sat'] as bool? ?? false,
    );
  }

  String get stateLabel {
    switch (state) {
      case 'probe':
        return 'Einschalten / Messen';
      case 'on':
        return 'Gerät läuft';
      case 'timer':
        return 'Standby erkannt';
      default:
        return 'Aus';
    }
  }

  String get reasonLabel {
    switch (reason) {
      case 'standby_timeout':
        return 'automatisch abgeschaltet (Standby)';
      case 'standby_detected':
        return 'Standby erkannt, Timer läuft';
      case 'button_on':
      case 'button_off':
        return 'per Taste';
      case 'api_on':
      case 'api_off':
        return 'per App';
      case 'boot':
        return 'nach Neustart';
      default:
        return reason;
    }
  }
}

class DeviceStatus {
  const DeviceStatus({
    required this.firmware,
    required this.mode,
    required this.ip,
    required this.rssi,
    required this.uptimeSeconds,
    required this.standbyMilliAmps,
    required this.onMilliAmps,
    required this.timeoutSeconds,
    required this.sockets,
  });

  final String firmware;
  final String mode;
  final String ip;
  final int rssi;
  final int uptimeSeconds;
  final int standbyMilliAmps;
  final int onMilliAmps;
  final int timeoutSeconds;
  final List<SocketStatus> sockets;

  bool get isSetupMode => mode == 'setup';

  factory DeviceStatus.fromJson(Map<String, dynamic> json) {
    final rawSockets = json['sockets'] as List<dynamic>? ?? const [];
    // Firmware < 0.1.5 liefert die Schwellen nur global -> als Fallback für
    // die Steckdosen verwenden, die keine eigenen Werte mitbringen.
    final standbyGlobal = (json['standby_ma'] as num?)?.toInt() ?? 0;
    final onGlobal = (json['on_ma'] as num?)?.toInt() ?? 0;
    return DeviceStatus(
      firmware: json['fw'] as String? ?? '?',
      mode: json['mode'] as String? ?? 'sta',
      ip: json['ip'] as String? ?? '',
      rssi: (json['rssi'] as num?)?.toInt() ?? 0,
      uptimeSeconds: (json['uptime_s'] as num?)?.toInt() ?? 0,
      standbyMilliAmps: standbyGlobal,
      onMilliAmps: onGlobal,
      timeoutSeconds: (json['timeout_s'] as num?)?.toInt() ?? 0,
      sockets: rawSockets
          .map((dynamic e) => SocketStatus.fromJson(
                e as Map<String, dynamic>,
                standbyFallback: standbyGlobal,
                onFallback: onGlobal,
              ))
          .toList(),
    );
  }
}

class WifiNetwork {
  const WifiNetwork({required this.ssid, required this.rssi, required this.encrypted});

  final String ssid;
  final int rssi;
  final bool encrypted;

  factory WifiNetwork.fromJson(Map<String, dynamic> json) {
    return WifiNetwork(
      ssid: json['ssid'] as String? ?? '',
      rssi: (json['rssi'] as num?)?.toInt() ?? -100,
      encrypted: json['enc'] as bool? ?? true,
    );
  }
}
