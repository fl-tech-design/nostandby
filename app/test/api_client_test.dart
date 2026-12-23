import 'package:flutter_test/flutter_test.dart';

import 'package:nostandby_app/api_client.dart';

void main() {
  group('supportsSocketThresholds', () {
    test('Firmware 0.1.5 und neuer unterstützt Schwellen je Steckdose', () {
      expect(supportsSocketThresholds('0.1.5'), isTrue);
      expect(supportsSocketThresholds('0.1.6'), isTrue);
      expect(supportsSocketThresholds('0.2.0'), isTrue);
      expect(supportsSocketThresholds('1.0.0'), isTrue);
    });

    test('ältere Firmware unterstützt es nicht (würde alle Dosen ändern)', () {
      expect(supportsSocketThresholds('0.1.4'), isFalse);
      expect(supportsSocketThresholds('0.1.0'), isFalse);
      expect(supportsSocketThresholds('0.0.9'), isFalse);
    });

    test('unbekannte Versionsangaben gelten als nicht unterstützt', () {
      expect(supportsSocketThresholds(''), isFalse);
      expect(supportsSocketThresholds('?'), isFalse);
      expect(supportsSocketThresholds('0.1'), isFalse);
      expect(supportsSocketThresholds('v0.1.5'), isFalse);
    });
  });
}