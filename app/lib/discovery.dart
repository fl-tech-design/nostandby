import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Ein per UDP-Broadcast gefundenes Gerät
class DiscoveredDevice {
  const DiscoveredDevice({required this.ip, required this.firmware, required this.mode});

  final String ip;
  final String firmware;
  final String mode;

  String get baseUrl => 'http://$ip';
}

/// Findet die Steckdose im lokalen Netz, ohne die IP zu kennen.
///
/// Ablauf: Broadcast "NOSTANDBY?" an UDP-Port 4210, das Gerät antwortet
/// mit JSON ({"device":"nostandby","ip":"192.168.0.50",...}).
class Discovery {
  static const int port = 4210;
  static const String _magic = 'NOSTANDBY?';

  static Future<List<DiscoveredDevice>> search({
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final found = <String, DiscoveredDevice>{};
    RawDatagramSocket? socket;

    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;

      socket.listen((RawSocketEvent event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket?.receive();
        if (datagram == null) return;
        try {
          final map = jsonDecode(utf8.decode(datagram.data)) as Map<String, dynamic>;
          if (map['device'] != 'nostandby') return;
          final ip = (map['ip'] as String?) ?? datagram.address.address;
          found[ip] = DiscoveredDevice(
            ip: ip,
            firmware: (map['fw'] as String?) ?? '',
            mode: (map['mode'] as String?) ?? 'sta',
          );
        } catch (_) {
          // kein JSON von uns -> ignorieren
        }
      });

      final payload = utf8.encode(_magic);
      final broadcast = InternetAddress('255.255.255.255');
      final end = DateTime.now().add(timeout);

      while (DateTime.now().isBefore(end)) {
        try {
          socket.send(payload, broadcast, port);
        } catch (_) {
          // Netzwerk nicht erreichbar -> weiter versuchen
        }
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
    } catch (_) {
      // Socket konnte nicht geöffnet werden
    } finally {
      socket?.close();
    }

    return found.values.toList();
  }
}
