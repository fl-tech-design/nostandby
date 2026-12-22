import 'api_client.dart';
import 'device.dart';
import 'discovery.dart';

/// Ergebnis eines Abgleichs zwischen Discovery-Funden und gespeicherten Geräten.
class FinderResult {
  const FinderResult({
    required this.found,
    required this.devices,
    required this.healed,
    required this.unmatched,
  });

  /// Alle per UDP gefundenen Steckdosen
  final List<DiscoveredDevice> found;

  /// Gespeicherte Geräte, ggf. mit korrigierter Adresse
  final List<NoStandbyDevice> devices;

  /// Namen der Geräte, deren Adresse automatisch korrigiert wurde
  final List<String> healed;

  /// Funde, die zu keinem gespeicherten Gerät gehören (neue Steckdosen)
  final List<DiscoveredDevice> unmatched;

  bool get foundNothing => found.isEmpty;
}

/// Prüft, ob ein Gerät unter [baseUrl] den [token] akzeptiert.
typedef TokenProbe = Future<bool> Function(String baseUrl, String token);

/// Ordnet gefundene Steckdosen den gespeicherten Einträgen zu.
///
/// Die Firmware liefert keine Geräte-ID und keinen Namen, deshalb läuft die
/// Zuordnung über den API-Token: Nur das Gerät, das auf den gespeicherten
/// Token antwortet, gehört zu diesem Eintrag. So heilt sich eine geänderte
/// DHCP-Adresse von selbst.
class DeviceFinder {
  DeviceFinder({TokenProbe? probe}) : _probe = probe ?? _probeWithStatus;

  final TokenProbe _probe;

  static Future<bool> _probeWithStatus(String baseUrl, String token) async {
    try {
      await ApiClient(baseUrl, token: token).status();
      return true;
    } on Exception {
      return false;
    }
  }

  Future<FinderResult> sync({
    required List<NoStandbyDevice> devices,
    required List<DiscoveredDevice> found,
  }) async {
    final List<NoStandbyDevice> updated = <NoStandbyDevice>[];
    final List<String> healed = <String>[];
    final Set<String> usedIps = <String>{};

    for (final NoStandbyDevice device in devices) {
      // Adresse stimmt noch -> nichts zu tun
      DiscoveredDevice? exact;
      for (final DiscoveredDevice candidate in found) {
        if (candidate.baseUrl == device.host) {
          exact = candidate;
          break;
        }
      }
      if (exact != null) {
        usedIps.add(exact.ip);
        updated.add(device);
        continue;
      }

      // Ohne Token lässt sich nichts zuordnen (Gerät noch im Setup-Modus)
      if (!device.hasToken) {
        updated.add(device);
        continue;
      }

      String? match;
      for (final DiscoveredDevice candidate in found) {
        if (usedIps.contains(candidate.ip)) continue;
        if (await _probe(candidate.baseUrl, device.token)) {
          match = candidate.ip;
          break;
        }
      }
      if (match == null) {
        updated.add(device);
        continue;
      }

      usedIps.add(match);
      healed.add(device.label);
      updated.add(device.copyWith(host: 'http://$match'));
    }

    final List<DiscoveredDevice> unmatched = found
        .where((DiscoveredDevice d) => !usedIps.contains(d.ip))
        .toList();

    return FinderResult(
      found: found,
      devices: updated,
      healed: healed,
      unmatched: unmatched,
    );
  }
}
