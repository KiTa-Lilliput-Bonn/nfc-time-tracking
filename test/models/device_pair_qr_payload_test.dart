import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/models/device_pair_qr_payload.dart';

void main() {
  group('DevicePairQrPayload.fromJsonMap', () {
    test('parses valid payload', () {
      final p = DevicePairQrPayload.fromJsonMap({
        't': 'pair-token-abc',
        'c': 'a' * 32,
        'n': 'Tablet 1',
        'u': 'http://192.168.1.10:8080',
      });
      expect(p.token, 'pair-token-abc');
      expect(p.clientId, 'a' * 32);
      expect(p.label, 'Tablet 1');
      expect(p.serverBaseUrl, 'http://192.168.1.10:8080');
    });

    test('rejects missing token', () {
      expect(
        () => DevicePairQrPayload.fromJsonMap({
          'c': 'id',
          'u': 'http://192.168.1.10:8080',
        }),
        throwsFormatException,
      );
    });

    test('rejects localhost server URL', () {
      expect(
        () => DevicePairQrPayload.fromJsonMap({
          't': 'tok',
          'c': 'id',
          'u': 'http://localhost:8080',
        }),
        throwsFormatException,
      );
    });

    test('rejects invalid scheme', () {
      expect(
        () => DevicePairQrPayload.fromJsonMap({
          't': 'tok',
          'c': 'id',
          'u': 'ftp://192.168.1.10:8080',
        }),
        throwsFormatException,
      );
    });
  });
}
