import 'device.dart';

/// QR-Code zum Weitergeben einer Steckdose an ein zweites Handy.
///
/// Format: `nostandby://device?v=1&n=<Name>&h=<Host>&t=<Token>`
///
/// **Achtung:** Der API-Token steht damit im Klartext in einem Bild –
/// nicht weitergeben und keine Screenshots davon machen. Nach einem
/// WLAN-Reset (Taster 4, 12 s) erzeugt die Firmware ein neues Token,
/// danach sind alte QR-Codes ungültig.
class DeviceQr {
  static const String scheme = 'nostandby';
  static const String action = 'device';
  static const int version = 1;

  /// Baut den QR-Inhalt für [device].
  static String encode(NoStandbyDevice device) {
    return Uri(
      scheme: scheme,
      host: action,
      queryParameters: <String, String>{
        'v': '$version',
        'n': device.label,
        'h': device.host,
        't': device.token,
      },
    ).toString();
  }

  /// Liest einen gescannten Code. Fremde Codes (z. B. WLAN-QR) -> null.
  static NoStandbyDevice? parse(String raw, {String? id}) {
    final String text = raw.trim();
    if (text.isEmpty) return null;

    final Uri uri;
    try {
      uri = Uri.parse(text);
    } on FormatException {
      return null;
    }
    if (uri.scheme != scheme || uri.host != action) return null;

    final Map<String, String> params = uri.queryParameters;
    // Unbekannte Version: nicht raten
    if (params['v'] != '$version') return null;

    final String host = NoStandbyDevice.normalizeHost(params['h'] ?? '');
    if (host.isEmpty) return null;

    final String token = (params['t'] ?? '').trim();
    final String name = (params['n'] ?? '').trim();

    return NoStandbyDevice(
      id: id ?? NoStandbyDevice.newId(),
      name: name.isEmpty ? host.replaceFirst(RegExp('^https?://'), '') : name,
      host: host,
      token: token,
    );
  }
}
