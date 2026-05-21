import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_time_tracking/services/nfc_service.dart';

class _FakeNfcPlatform implements NfcPlatform {
  NfcAvailability availability = NfcAvailability.disabled;
  void Function(List<int> identifierBytes)? onDiscovered;
  bool didStop = false;

  @override
  Future<NfcAvailability> checkAvailability() async => availability;

  @override
  Future<void> startSession({
    required void Function(List<int> identifierBytes) onDiscovered,
  }) async {
    this.onDiscovered = onDiscovered;
  }

  @override
  Future<void> stopSession() async {
    didStop = true;
  }
}

void main() {
  group('NfcManagerService', () {
    late _FakeNfcPlatform platform;
    late NfcManagerService service;

    setUp(() {
      platform = _FakeNfcPlatform();
      service = NfcManagerService(platform: platform);
    });

    test('isAvailable returns true when NFC is enabled', () async {
      platform.availability = NfcAvailability.enabled;

      final available = await service.isAvailable();
      expect(available, isTrue);
    });

    test('startListening forwards discovered tag id as normalized hex', () async {
      String? observedTagId;
      await service.startListening(
        onTagDiscovered: (tagId) => observedTagId = tagId,
      );

      platform.onDiscovered?.call([4, 162, 243, 177]);

      expect(observedTagId, '04:A2:F3:B1');
    });

    test('stopListening stops the NFC session', () async {
      await service.stopListening();
      expect(platform.didStop, isTrue);
    });
  });
}
