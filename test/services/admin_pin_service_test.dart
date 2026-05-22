import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/services/admin_pin_brute_force_guard.dart';
import 'package:nfc_time_tracking/services/admin_pin_service.dart';
import 'package:nfc_time_tracking/services/secure_string_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late InMemorySecureStringStore secureStore;
  late AdminPinBruteForceGuard guard;
  late AdminPinService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    secureStore = InMemorySecureStringStore();
    guard = AdminPinBruteForceGuard(preferences: prefs);
    service = AdminPinService(
      preferences: prefs,
      secureStore: secureStore,
      bruteForceGuard: guard,
      random: Random(42),
    );
    await service.ensureLoaded();
  });

  test('setPin and verifyPin succeed', () async {
    await service.setPin('123456');
    expect(service.isPinConfigured, isTrue);
    final result = await service.verifyPin('123456');
    expect(result.isSuccess, isTrue);
  });

  test('verifyPin rejects wrong pin', () async {
    await service.setPin('123456');
    final result = await service.verifyPin('000000');
    expect(result.kind, AdminPinVerifyResultKind.wrongPin);
  });

  test('verifyPin rejects invalid format', () async {
    await service.setPin('123456');
    final result = await service.verifyPin('12');
    expect(result.kind, AdminPinVerifyResultKind.invalidFormat);
  });

  test('changePin updates hash', () async {
    await service.setPin('123456');
    await service.changePin(currentPin: '123456', newPin: '654321');
    expect((await service.verifyPin('123456')).isSuccess, isFalse);
    expect((await service.verifyPin('654321')).isSuccess, isTrue);
  });
}
