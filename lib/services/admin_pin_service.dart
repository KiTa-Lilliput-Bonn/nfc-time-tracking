import 'dart:math';

import 'package:nfc_time_tracking/crypto/argon2_phc.dart';
import 'package:nfc_time_tracking/services/admin_pin_brute_force_guard.dart';
import 'package:nfc_time_tracking/services/secure_string_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AdminPinVerifyResultKind {
  success,
  wrongPin,
  lockedOut,
  invalidFormat,
  notConfigured,
}

class AdminPinVerifyResult {
  const AdminPinVerifyResult({
    required this.kind,
    this.retryAfterSeconds,
  });

  static const success = AdminPinVerifyResult(
    kind: AdminPinVerifyResultKind.success,
  );
  static const wrongPin = AdminPinVerifyResult(
    kind: AdminPinVerifyResultKind.wrongPin,
  );
  static const invalidFormat = AdminPinVerifyResult(
    kind: AdminPinVerifyResultKind.invalidFormat,
  );
  static const notConfigured = AdminPinVerifyResult(
    kind: AdminPinVerifyResultKind.notConfigured,
  );

  static AdminPinVerifyResult lockedOut(int? retryAfterSeconds) {
    return AdminPinVerifyResult(
      kind: AdminPinVerifyResultKind.lockedOut,
      retryAfterSeconds: retryAfterSeconds,
    );
  }

  final AdminPinVerifyResultKind kind;
  final int? retryAfterSeconds;

  bool get isSuccess => kind == AdminPinVerifyResultKind.success;
}

class AdminPinService {
  AdminPinService({
    required SharedPreferences preferences,
    required SecureStringStore secureStore,
    required AdminPinBruteForceGuard bruteForceGuard,
    Random? random,
  })  : _preferences = preferences,
        _secureStore = secureStore,
        _bruteForceGuard = bruteForceGuard,
        _random = random ?? Random.secure();

  static const String _pinHashKey = 'admin_pin_hash_phc';
  static final RegExp _pinFormat = RegExp(r'^\d{6}$');

  final SharedPreferences _preferences;
  final SecureStringStore _secureStore;
  final AdminPinBruteForceGuard _bruteForceGuard;
  final Random _random;

  String? _cachedHashPhc;
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final raw = await readStringWithLegacyMigration(
      secure: _secureStore,
      prefs: _preferences,
      key: _pinHashKey,
    );
    final trimmed = raw?.trim();
    _cachedHashPhc =
        trimmed == null || trimmed.isEmpty ? null : trimmed;
    _loaded = true;
  }

  bool get isPinConfigured {
    final h = _cachedHashPhc;
    return h != null && h.isNotEmpty;
  }

  void _validatePinFormat(String pin) {
    if (!_pinFormat.hasMatch(pin)) {
      throw ArgumentError('PIN muss genau 6 Ziffern haben.');
    }
  }

  Future<AdminPinVerifyResult> verifyPin(String pin) async {
    await ensureLoaded();
    if (!isPinConfigured) {
      return AdminPinVerifyResult.notConfigured;
    }
    if (!_pinFormat.hasMatch(pin)) {
      return AdminPinVerifyResult.invalidFormat;
    }

    final lock = _bruteForceGuard.status();
    if (lock.blocked) {
      return AdminPinVerifyResult.lockedOut(lock.retryAfterSeconds);
    }

    final ok = await verifySecretAgainstArgon2idPhc(pin, _cachedHashPhc!);
    if (ok) {
      _bruteForceGuard.recordSuccess();
      return AdminPinVerifyResult.success;
    }

    _bruteForceGuard.recordFailure();
    final after = _bruteForceGuard.status();
    if (after.blocked) {
      return AdminPinVerifyResult.lockedOut(after.retryAfterSeconds);
    }
    return AdminPinVerifyResult.wrongPin;
  }

  Future<void> setPin(String newPin) async {
    await ensureLoaded();
    if (isPinConfigured) {
      throw StateError('Admin-PIN ist bereits eingerichtet.');
    }
    _validatePinFormat(newPin);
    final phc = await hashSecretToArgon2idPhc(newPin, _random);
    await _secureStore.write(_pinHashKey, phc);
    await _preferences.remove(_pinHashKey);
    _cachedHashPhc = phc;
    _loaded = true;
    _bruteForceGuard.recordSuccess();
  }

  Future<void> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    await ensureLoaded();
    if (!isPinConfigured) {
      throw StateError('Admin-PIN ist nicht eingerichtet.');
    }
    _validatePinFormat(newPin);
    final verify = await verifyPin(currentPin);
    if (!verify.isSuccess) {
      if (verify.kind == AdminPinVerifyResultKind.lockedOut) {
        throw StateError(
          'Zu viele Fehlversuche. Bitte später erneut versuchen.',
        );
      }
      throw ArgumentError('Aktuelle PIN ist falsch.');
    }
    final phc = await hashSecretToArgon2idPhc(newPin, _random);
    await _secureStore.write(_pinHashKey, phc);
    await _preferences.remove(_pinHashKey);
    _cachedHashPhc = phc;
    _loaded = true;
  }
}
