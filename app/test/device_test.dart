import 'package:flutter_test/flutter_test.dart';

import 'package:nostandby_app/device.dart';

void main() {
  group('NoStandbyDevice', () {
    test('normalisiert Adressen (Schema, Schrägstrich)', () {
      expect(NoStandbyDevice.normalizeHost('192.168.1.225'),
          'http://192.168.1.225');
      expect(NoStandbyDevice.normalizeHost(' http://nostandby.local/ '),
          'http://nostandby.local');
      expect(NoStandbyDevice.normalizeHost('https://example.org//'),
          'https://example.org');
      expect(NoStandbyDevice.normalizeHost(''), '');
    });

    test('kürzt die Adresse für die Anzeige', () {
      const device = NoStandbyDevice(
        id: 'd1',
        name: 'Wohnzimmer',
        host: 'http://192.168.1.225',
        token: 'abc',
      );

      expect(device.shortHost, '192.168.1.225');
      expect(device.hasToken, isTrue);
      expect(device.isUnconfigured, isFalse);
      expect(device.label, 'Wohnzimmer');
    });

    test('ohne Namen wird die Adresse angezeigt', () {
      const device = NoStandbyDevice(
        id: 'd1',
        name: '   ',
        host: 'http://192.168.4.1',
        token: '',
      );

      expect(device.label, '192.168.4.1');
      expect(device.isUnconfigured, isTrue);
    });

    test('JSON-Round-Trip', () {
      const device = NoStandbyDevice(
        id: 'd7',
        name: 'Küche',
        host: 'http://192.168.1.225',
        token: '00ff',
      );

      final copy = NoStandbyDevice.fromJson(device.toJson());

      expect(copy.id, 'd7');
      expect(copy.name, 'Küche');
      expect(copy.host, 'http://192.168.1.225');
      expect(copy.token, '00ff');
    });

    test('fromJson verträgt fehlende Felder', () {
      final device = NoStandbyDevice.fromJson(<String, dynamic>{
        'host': '192.168.4.1',
      });

      expect(device.host, 'http://192.168.4.1');
      expect(device.token, '');
      expect(device.id, isNotEmpty);
    });

    test('copyWith ändert nur die genannten Felder', () {
      const device = NoStandbyDevice(
        id: 'd1',
        name: 'A',
        host: 'http://192.168.1.10',
        token: 'aa',
      );

      final moved = device.copyWith(host: 'http://192.168.1.11');

      expect(moved.id, 'd1');
      expect(moved.name, 'A');
      expect(moved.host, 'http://192.168.1.11');
      expect(moved.token, 'aa');
    });
  });
}
