import 'package:flutter_test/flutter_test.dart';

import 'package:nostandby_app/device.dart';
import 'package:nostandby_app/device_qr.dart';

void main() {
  group('DeviceQr', () {
    const device = NoStandbyDevice(
      id: 'd1',
      name: 'Steckdose Wohnzimmer',
      host: 'http://192.168.1.225',
      token: 'a1b2c3d4e5f60718293a4b5c6d7e8f90',
    );

    test('encode/parse ist verlustfrei', () {
      final parsed = DeviceQr.parse(DeviceQr.encode(device));

      expect(parsed, isNotNull);
      expect(parsed!.name, 'Steckdose Wohnzimmer');
      expect(parsed.host, 'http://192.168.1.225');
      expect(parsed.token, 'a1b2c3d4e5f60718293a4b5c6d7e8f90');
    });

    test('kodiert Umlaute und Sonderzeichen im Namen', () {
      const tricky = NoStandbyDevice(
        id: 'd2',
        name: 'Küche & Flur (Nr. 2)',
        host: 'http://nostandby.local',
        token: 'ff',
      );

      final parsed = DeviceQr.parse(DeviceQr.encode(tricky));

      expect(parsed!.name, 'Küche & Flur (Nr. 2)');
      expect(parsed.host, 'http://nostandby.local');
    });

    test('übernimmt eine vorhandene Kennung', () {
      final parsed = DeviceQr.parse(DeviceQr.encode(device), id: 'fest');

      expect(parsed!.id, 'fest');
    });

    test('ignoriert fremde Codes', () {
      expect(DeviceQr.parse(''), isNull);
      expect(DeviceQr.parse('   '), isNull);
      expect(DeviceQr.parse('WIFI:S:Netz;T:WPA;P:pass;;'), isNull);
      expect(DeviceQr.parse('https://example.com'), isNull);
      expect(DeviceQr.parse('nostandby://device'), isNull);
    });

    test('lehnt unbekannte Versionen ab', () {
      expect(
        DeviceQr.parse('nostandby://device?v=2&n=A&h=http://192.168.1.5&t=x'),
        isNull,
      );
    });

    test('ergänzt fehlendes Schema in der Adresse', () {
      final parsed =
          DeviceQr.parse('nostandby://device?v=1&n=A&h=192.168.1.5&t=00');

      expect(parsed!.host, 'http://192.168.1.5');
    });
  });
}
