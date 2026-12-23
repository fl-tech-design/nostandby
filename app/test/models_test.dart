import 'package:flutter_test/flutter_test.dart';

import 'package:nostandby_app/models.dart';

void main() {
  group('SocketStatus', () {
    test('liest alle Felder aus der API-Antwort', () {
      final socket = SocketStatus.fromJson(<String, dynamic>{
        'id': 2,
        'relay': true,
        'state': 'timer',
        'reason': 'standby_detected',
        'left_s': 95,
        'ma': 12.5,
        'w': 2.9,
        'raw': 861,
        'offset': 852,
        'cpa': 31.97,
        'sat': false,
      });

      expect(socket.id, 2);
      expect(socket.relay, isTrue);
      expect(socket.leftSeconds, 95);
      expect(socket.milliAmps, 12.5);
      expect(socket.stateLabel, 'Standby erkannt');
      expect(socket.reasonLabel, 'Standby erkannt, Timer läuft');
    });

    test('verträgt fehlende Felder', () {
      final socket = SocketStatus.fromJson(<String, dynamic>{'id': 1});

      expect(socket.id, 1);
      expect(socket.relay, isFalse);
      expect(socket.state, 'off');
      expect(socket.stateLabel, 'Aus');
      expect(socket.watts, 0);
      expect(socket.saturated, isFalse);
    });

    test('meldet Messbereichsüberschreitung', () {
      final socket = SocketStatus.fromJson(<String, dynamic>{
        'id': 3,
        'relay': true,
        'state': 'on',
        'raw': 1023,
        'sat': true,
      });

      expect(socket.saturated, isTrue);
      expect(socket.stateLabel, 'Gerät läuft');
    });
    test('liest die Schwellen je Steckdose (ab Firmware 0.1.5)', () {
      final socket = SocketStatus.fromJson(<String, dynamic>{
        'id': 2,
        'standby_ma': 40,
        'on_ma': 75,
      });

      expect(socket.standbyMilliAmps, 40);
      expect(socket.onMilliAmps, 75);
    });

    test('nutzt die globalen Schwellen als Fallback (Firmware < 0.1.5)', () {
      final socket = SocketStatus.fromJson(
        <String, dynamic>{'id': 3},
        standbyFallback: 55,
        onFallback: 80,
      );

      expect(socket.standbyMilliAmps, 55);
      expect(socket.onMilliAmps, 80);
    });
  });

  group('DeviceStatus', () {
    test('liest Gerätestatus inklusive Steckdosenliste', () {
      final status = DeviceStatus.fromJson(<String, dynamic>{
        'fw': '1.0.0',
        'mode': 'sta',
        'ip': '192.168.0.50',
        'rssi': -61,
        'uptime_s': 1200,
        'standby_ma': 25,
        'on_ma': 60,
        'timeout_s': 120,
        'sockets': <dynamic>[
          <String, dynamic>{'id': 1, 'relay': false, 'state': 'off'},
          <String, dynamic>{'id': 2, 'relay': true, 'state': 'on'},
          <String, dynamic>{'id': 3, 'relay': true, 'state': 'timer', 'left_s': 30},
        ],
      });

      expect(status.firmware, '1.0.0');
      expect(status.isSetupMode, isFalse);
      expect(status.timeoutSeconds, 120);
      expect(status.sockets, hasLength(3));
      expect(status.sockets[2].leftSeconds, 30);
    });

    test('erkennt den Setup-Modus', () {
      final status = DeviceStatus.fromJson(<String, dynamic>{'mode': 'setup'});
      expect(status.isSetupMode, isTrue);
      expect(status.sockets, isEmpty);
    });

    test('gibt globale Schwellen an Steckdosen ohne eigene Werte weiter', () {
      final status = DeviceStatus.fromJson(<String, dynamic>{
        'fw': '0.1.4',
        'standby_ma': 55,
        'on_ma': 80,
        'sockets': <dynamic>[
          <String, dynamic>{'id': 1},
          <String, dynamic>{'id': 2, 'standby_ma': 100, 'on_ma': 300},
        ],
      });

      expect(status.sockets[0].standbyMilliAmps, 55);
      expect(status.sockets[0].onMilliAmps, 80);
      expect(status.sockets[1].standbyMilliAmps, 100);
      expect(status.sockets[1].onMilliAmps, 300);
    });
  });
}
