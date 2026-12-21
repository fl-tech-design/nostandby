// Liest WLAN-Zugangsdaten aus einem Router-QR-Code.
//
// Format (Android/iOS-Standard): WIFI:S:<SSID>;T:<WPA|WEP|nopass>;P:<Passwort>;H:<true|false>;;
// Sonderzeichen im Wert werden mit Backslash maskiert (\; \, \: \\ \").

/// Zugangsdaten aus einem WLAN-QR-Code.
class WifiCredentials {
  const WifiCredentials({
    required this.ssid,
    required this.password,
    required this.security,
    required this.hidden,
  });

  final String ssid;
  final String password;

  /// Verschlüsselung laut QR-Code: WPA, WEP oder NOPASS.
  final String security;

  /// Verstecktes Netz (H:true).
  final bool hidden;

  /// Offenes Netz ohne Passwort.
  bool get isOpen => security == 'NOPASS';

  @override
  String toString() =>
      'WifiCredentials($ssid, $security, versteckt: $hidden)';
}

/// Parser für Router-QR-Codes (`WIFI:S:...;T:...;P:...;;`).
class WifiQr {
  const WifiQr._();

  static const String _prefix = 'WIFI:';

  /// Liefert die Zugangsdaten oder `null`, wenn der Code kein WLAN-QR ist.
  static WifiCredentials? parse(String raw) {
    final String text = raw.trim();
    if (text.length <= _prefix.length) return null;
    if (text.substring(0, _prefix.length).toUpperCase() != _prefix) return null;

    final Map<String, String> fields = <String, String>{};
    final StringBuffer value = StringBuffer();
    String? key;
    bool escaped = false;

    for (int i = _prefix.length; i < text.length; i++) {
      final String ch = text[i];
      if (escaped) {
        value.write(ch);
        escaped = false;
        continue;
      }
      if (ch == '\\') {
        escaped = true;
        continue;
      }
      if (ch == ':') {
        if (key == null) {
          key = value.toString().toUpperCase();
          value.clear();
        } else {
          // Doppelpunkt im Wert (nicht maskiert) wird toleriert
          value.write(ch);
        }
        continue;
      }
      if (ch == ';') {
        if (key != null) fields[key] = value.toString();
        key = null;
        value.clear();
        continue;
      }
      value.write(ch);
    }
    // Letztes Feld, falls das abschließende ';' fehlt
    if (key != null) fields[key] = value.toString();

    final String ssid = fields['S'] ?? '';
    if (ssid.isEmpty) return null;

    final String security = (fields['T'] ?? 'WPA').toUpperCase();
    final String password = security == 'NOPASS' ? '' : (fields['P'] ?? '');
    final bool hidden = (fields['H'] ?? '').toLowerCase() == 'true';

    return WifiCredentials(
      ssid: ssid,
      password: password,
      security: security,
      hidden: hidden,
    );
  }
}
