import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nostandby_app/device.dart';
import 'package:nostandby_app/device_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DeviceStore', () {
    test('migriert die Einzelwerte aus App 0.3.x', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        DeviceStore.legacyHostKey: '192.168.1.225',
        DeviceStore.legacyTokenKey: 'abc123',
      });
      final prefs = await SharedPreferences.getInstance();

      final store = await DeviceStore.load(prefs);

      expect(store.devices, hasLength(1));
      expect(store.devices.first.name, 'Steckdose 1');
      expect(store.devices.first.host, 'http://192.168.1.225');
      expect(store.devices.first.token, 'abc123');
      expect(store.active, isNotNull);
      expect(prefs.getString(DeviceStore.legacyHostKey), isNull);
      expect(prefs.getString(DeviceStore.legacyTokenKey), isNull);
    });

    test('startet ohne Altwerte leer', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final store = await DeviceStore.load(prefs);

      expect(store.devices, isEmpty);
      expect(store.active, isNull);
      expect(store.activeId, '');
    });

    test('verträgt kaputtes JSON ohne Absturz', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        DeviceStore.devicesKey: '{kein json',
      });
      final prefs = await SharedPreferences.getInstance();

      final store = await DeviceStore.load(prefs);

      expect(store.devices, isEmpty);
    });

    test('ensureDevice legt die Standard-Steckdose an', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = await DeviceStore.load(prefs);

      final device = await store.ensureDevice();

      expect(device.host, NoStandbyDevice.setupHost);
      expect(device.token, '');
      expect(store.active?.id, device.id);
      // erneutes Aufrufen legt kein zweites Gerät an
      await store.ensureDevice();
      expect(store.devices, hasLength(1));
    });

    test('removePlaceholders räumt nur 192.168.4.1 ohne Token weg', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = await DeviceStore.load(prefs);

      // Platzhalter aus App 0.4.0 (frische Installation)
      await store.add(
        const NoStandbyDevice(
          id: 'p',
          name: 'Steckdose 1',
          host: NoStandbyDevice.setupHost,
          token: '',
        ),
      );
      // echtes Gerät im Heimnetz
      await store.add(
        const NoStandbyDevice(
          id: 'e',
          name: 'Küche',
          host: 'http://192.168.1.11',
          token: 'bb',
        ),
      );
      // echtes Gerät im Setup-Modus: Setup-Adresse, aber mit Token
      await store.add(
        const NoStandbyDevice(
          id: 's',
          name: 'Flur',
          host: NoStandbyDevice.setupHost,
          token: 'cc',
        ),
      );
      await store.setActive('p');

      final int removed = await store.removePlaceholders();

      expect(removed, 1);
      expect(store.devices.map((NoStandbyDevice d) => d.id), <String>['e', 's']);
      // aktives Gerät war der Platzhalter -> erstes verbleibendes wird aktiv
      expect(store.activeId, 'e');

      final reloaded = await DeviceStore.load(prefs);
      expect(reloaded.devices, hasLength(2));
      expect(await reloaded.removePlaceholders(), 0);
    });

    test('add/update/remove/setActive werden gespeichert', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = await DeviceStore.load(prefs);

      final first = await store.add(
        const NoStandbyDevice(
          id: 'd1',
          name: 'Wohnzimmer',
          host: 'http://192.168.1.10',
          token: 'aa',
        ),
      );
      final second = await store.add(
        const NoStandbyDevice(
          id: 'd2',
          name: 'Küche',
          host: 'http://192.168.1.11',
          token: 'bb',
        ),
      );

      // neues Gerät wird aktiv
      expect(store.active?.id, second.id);

      await store.update(first.copyWith(name: 'Wohnzimmer TV'));
      await store.setActive(first.id);

      // neu laden -> alles wieder da
      final reloaded = await DeviceStore.load(prefs);
      expect(reloaded.devices, hasLength(2));
      expect(reloaded.active?.id, 'd1');
      expect(reloaded.active?.name, 'Wohnzimmer TV');

      await reloaded.remove('d1');
      expect(reloaded.devices, hasLength(1));
      expect(reloaded.active?.id, 'd2');

      final again = await DeviceStore.load(prefs);
      expect(again.devices, hasLength(1));
      expect(again.devices.first.id, 'd2');
    });

    test('findDuplicate erkennt gleichen Host und gleichen Token', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = await DeviceStore.load(prefs);

      await store.add(
        const NoStandbyDevice(
          id: 'd1',
          name: 'A',
          host: 'http://192.168.1.10',
          token: 'aa',
        ),
      );

      expect(
        store.findDuplicate(host: '192.168.1.10', token: '')?.id,
        'd1',
      );
      expect(
        store.findDuplicate(host: 'http://192.168.1.99', token: 'aa')?.id,
        'd1',
      );
      expect(
        store.findDuplicate(host: 'http://192.168.1.99', token: 'zz'),
        isNull,
      );
      // eigenes Gerät beim Bearbeiten ignorieren
      expect(
        store.findDuplicate(
          host: 'http://192.168.1.10',
          token: 'aa',
          ignoreId: 'd1',
        ),
        isNull,
      );
    });
  });
}
