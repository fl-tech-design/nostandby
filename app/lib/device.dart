/// Eine in der App gespeicherte NoStandby-Steckdose.
///
/// Die [id] wird lokal vergeben und bleibt stabil, auch wenn das Gerät im
/// Heimnetz eine neue IP bekommt – die Adresse steckt in [host].
class NoStandbyDevice {
  const NoStandbyDevice({
    required this.id,
    required this.name,
    required this.host,
    required this.token,
  });

  /// Adresse des Geräts im Setup-Modus (eigener Access Point)
  static const String setupHost = 'http://192.168.4.1';

  /// Lokale Kennung, unabhängig von IP und Token
  final String id;

  /// Anzeigename, z. B. "Steckdose Wohnzimmer"
  final String name;

  /// Basis-URL inklusive Schema, ohne Schrägstrich am Ende
  final String host;

  /// API-Token (leer = noch nicht gekoppelt)
  final String token;

  String get shortHost => host
      .replaceFirst(RegExp('^https?://'), '')
      .replaceFirst(RegExp('/+\$'), '');

  bool get hasToken => token.isNotEmpty;

  /// Noch nicht eingerichtet: Standardadresse ohne gekoppeltes Token
  bool get isUnconfigured => !hasToken && host == setupHost;

  /// Anzeigename mit Rückfall auf die Adresse
  String get label => name.trim().isEmpty ? shortHost : name.trim();

  NoStandbyDevice copyWith({String? name, String? host, String? token}) {
    return NoStandbyDevice(
      id: id,
      name: name ?? this.name,
      host: host ?? this.host,
      token: token ?? this.token,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'host': host,
        'token': token,
      };

  factory NoStandbyDevice.fromJson(Map<String, dynamic> json) {
    return NoStandbyDevice(
      id: (json['id'] as String?) ?? newId(),
      name: (json['name'] as String?) ?? '',
      host: normalizeHost((json['host'] as String?) ?? ''),
      token: ((json['token'] as String?) ?? '').trim(),
    );
  }

  /// Ergänzt ein fehlendes Schema und entfernt Schrägstriche am Ende.
  static String normalizeHost(String input) {
    var host = input.trim();
    if (host.isEmpty) return '';
    if (!host.startsWith('http://') && !host.startsWith('https://')) {
      host = 'http://$host';
    }
    while (host.endsWith('/')) {
      host = host.substring(0, host.length - 1);
    }
    return host;
  }

  /// Neue lokale Kennung (zeitbasiert; innerhalb einer App eindeutig genug)
  static String newId() =>
      'd${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
}
