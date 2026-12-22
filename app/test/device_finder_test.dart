import 'package:flutter_test/flutter_test.dart';

import 'package:nostandby_app/device.dart';
import 'package:nostandby_app/device_finder.dart';
import 'package:nostandby_app/discovery.dart';

void main() {
  const NoStandbyDevice doseA = NoStandbyDevice(
    id: 'a',
    name: 'Dose A',
    host: 'http://192.168.1.10',
    token: 'aaa',
  );
  const NoStandbyDevice doseB = NoStandbyDevice(
    id: 'b',
    name: 'Dose B',
    host: 'http://192.168.1.11',
    token: 'bbb',
  );

  DiscoveredDevice found(String ip) =>
      DiscoveredDevice(ip: ip, firmware: '0.1.4', mode: 'sta');

  group('DeviceFinder.sync', () {
    test('heilt eine geänderte IP über den Token', () async {
      final finder = DeviceFinder(
        probe: (String baseUrl, String token) async =>
            token == 'bbb' && baseUrl == 'http://192.168.1.21',
      );

      final result = await finder.sync(
        devices: const <NoStandbyDevice>[doseA, doseB],
        found: <DiscoveredDevice>[
          found('192.168.1.10'),
          found('192.168.1.21'),
        ],
      );

      expect(result.healed, <String>['Dose B']);
      expect(
        result.devices.firstWhere((NoStandbyDevice d) => d.id == 'b').host,
        'http://192.168.1.21',
      );
      expect(
        result.devices.firstWhere((NoStandbyDevice d) => d.id == 'a').host,
        'http://192.168.1.10',
      );
      expect(result.unmatched, isEmpty);
    });

    test('meldet fremde Steckdosen als neue Funde', () async {
      final finder = DeviceFinder(
        probe: (String baseUrl, String token) async => false,
      );

      final result = await finder.sync(
        devices: const <NoStandbyDevice>[doseA],
        found: <DiscoveredDevice>[
          found('192.168.1.10'),
          found('192.168.1.30'),
        ],
      );

      expect(result.healed, isEmpty);
      expect(result.unmatched, hasLength(1));
      expect(result.unmatched.first.ip, '192.168.1.30');
    });

    test('Gerät ohne Token bleibt unangetastet', () async {
      const NoStandbyDevice neu = NoStandbyDevice(
        id: 'n',
        name: 'Neu',
        host: NoStandbyDevice.setupHost,
        token: '',
      );

      final finder = DeviceFinder(
        probe: (String baseUrl, String token) async => true,
      );

      final result = await finder.sync(
        devices: const <NoStandbyDevice>[neu],
        found: <DiscoveredDevice>[found('192.168.1.30')],
      );

      expect(result.healed, isEmpty);
      expect(result.devices.single.host, NoStandbyDevice.setupHost);
      expect(result.unmatched, hasLength(1));
    });

    test('ohne Discovery-Treffer bleibt alles unverändert', () async {
      final finder = DeviceFinder(
        probe: (String baseUrl, String token) async => true,
      );

      final result = await finder.sync(
        devices: const <NoStandbyDevice>[doseA, doseB],
        found: const <DiscoveredDevice>[],
      );

      expect(result.foundNothing, isTrue);
      expect(result.healed, isEmpty);
      expect(result.devices.first.host, 'http://192.168.1.10');
    });

    test('zwei Geräte mit gleichem Token werden nicht doppelt vergeben', () async {
      // Geklonte Firmware: beide antworten auf denselben Token. Die erste
      // Zuordnung gewinnt, der zweite Eintrag bleibt unverändert.
      final finder = DeviceFinder(
        probe: (String baseUrl, String token) async => token == 'aaa',
      );

      final result = await finder.sync(
        devices: const <NoStandbyDevice>[doseA, doseB],
        found: <DiscoveredDevice>[found('192.168.1.40')],
      );

      expect(result.healed, <String>['Dose A']);
      expect(
        result.devices.firstWhere((NoStandbyDevice d) => d.id == 'b').host,
        'http://192.168.1.11',
      );
      expect(result.unmatched, isEmpty);
    });
  });
}
