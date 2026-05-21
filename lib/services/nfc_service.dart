import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

abstract class NfcService {
  Future<bool> isAvailable();
  Future<void> startListening({
    required void Function(String tagId) onTagDiscovered,
  });
  Future<void> stopListening();
}

abstract class NfcPlatform {
  Future<NfcAvailability> checkAvailability();
  Future<void> startSession({
    required void Function(List<int> identifierBytes) onDiscovered,
  });
  Future<void> stopSession();
}

class NfcManagerPlatform implements NfcPlatform {
  NfcManagerPlatform([NfcManager? manager]) : _manager = manager ?? NfcManager.instance;

  final NfcManager _manager;

  @override
  Future<NfcAvailability> checkAvailability() {
    return _manager.checkAvailability();
  }

  @override
  Future<void> startSession({
    required void Function(List<int> identifierBytes) onDiscovered,
  }) {
    return _manager.startSession(
      pollingOptions: Set<NfcPollingOption>.from(NfcPollingOption.values),
      onDiscovered: (tag) async {
        final androidTag = NfcTagAndroid.from(tag);
        final idBytes = androidTag?.id.toList() ?? <int>[];
        onDiscovered(idBytes);
      },
    );
  }

  @override
  Future<void> stopSession() {
    return _manager.stopSession();
  }
}

class NfcManagerService implements NfcService {
  NfcManagerService({NfcPlatform? platform}) : _platform = platform ?? NfcManagerPlatform();

  final NfcPlatform _platform;

  @override
  Future<bool> isAvailable() async {
    final availability = await _platform.checkAvailability();
    return availability == NfcAvailability.enabled;
  }

  @override
  Future<void> startListening({
    required void Function(String tagId) onTagDiscovered,
  }) async {
    await _platform.startSession(
      onDiscovered: (bytes) {
        if (bytes.isEmpty) return;
        onTagDiscovered(_normalizeTagId(bytes));
      },
    );
  }

  @override
  Future<void> stopListening() {
    return _platform.stopSession();
  }

  static String _normalizeTagId(List<int> bytes) {
    return bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(':');
  }
}
