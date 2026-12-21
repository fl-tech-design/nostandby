import 'package:flutter_test/flutter_test.dart';

import 'package:nostandby_app/wifi_qr.dart';

void main() {
  group('WifiQr.parse', () {
    test('liest Standard-Router-QR (WPA)', () {
      final credentials = WifiQr.parse('WIFI:S:yallo_0625527;T:WPA;P:geheim123;;');

      expect(credentials, isNotNull);
      expect(credentials!.ssid, 'yallo_0625527');
      expect(credentials.password, 'geheim123');
      expect(credentials.security, 'WPA');
      expect(credentials.hidden, isFalse);
      expect(credentials.isOpen, isFalse);
    });

    test('löst maskierte Sonderzeichen auf', () {
      final credentials =
          WifiQr.parse(r'WIFI:S:Mein\;Netz;T:WPA;P:a\;b\,c\:d\\e;;');

      expect(credentials!.ssid, 'Mein;Netz');
      expect(credentials.password, r'a;b,c:d\e');
    });

    test('offenes Netz (T:nopass) hat kein Passwort', () {
      final credentials = WifiQr.parse('WIFI:S:Gast;T:nopass;P:;H:false;;');

      expect(credentials!.ssid, 'Gast');
      expect(credentials.password, '');
      expect(credentials.isOpen, isTrue);
    });

    test('verstecktes Netz (H:true)', () {
      final credentials = WifiQr.parse('WIFI:S:Versteckt;T:WEP;P:abc;H:true;;');

      expect(credentials!.hidden, isTrue);
      expect(credentials.security, 'WEP');
      expect(credentials.password, 'abc');
    });

    test('kommt ohne abschließendes Semikolon aus', () {
      final credentials = WifiQr.parse('WIFI:S:Netz;T:WPA;P:pass');

      expect(credentials!.ssid, 'Netz');
      expect(credentials.password, 'pass');
    });

    test('toleriert unmaskierten Doppelpunkt im Passwort', () {
      final credentials = WifiQr.parse('WIFI:S:Netz;T:WPA;P:ab:cd;;');

      expect(credentials!.password, 'ab:cd');
    });

    test('ignoriert Fremdcodes und leere SSID', () {
      expect(WifiQr.parse(''), isNull);
      expect(WifiQr.parse('   '), isNull);
      expect(WifiQr.parse('https://example.com'), isNull);
      expect(WifiQr.parse('WIFI:'), isNull);
      expect(WifiQr.parse('WIFI:S:;T:WPA;P:x;;'), isNull);
    });

    test('Groß-/Kleinschreibung ist egal', () {
      final credentials = WifiQr.parse('wifi:s:Klein;t:wpa;p:pass;;');

      expect(credentials!.ssid, 'Klein');
      expect(credentials.security, 'WPA');
      expect(credentials.password, 'pass');
    });
  });
}
