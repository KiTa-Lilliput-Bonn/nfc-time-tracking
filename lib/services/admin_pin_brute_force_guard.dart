import 'package:shared_preferences/shared_preferences.dart';

/// Schützt die Admin-PIN vor Brute-Force (persistent über App-Neustarts).
///
/// Nach [maxFailures] fehlgeschlagenen Versuchen: [lockoutDuration] Sperre.
/// Erfolgreiche Authentifizierung setzt den Zähler zurück.
class AdminPinBruteForceGuard {
  AdminPinBruteForceGuard({
    required SharedPreferences preferences,
    DateTime Function()? clock,
    this.maxFailures = 10,
    this.lockoutDuration = const Duration(minutes: 15),
  })  : _preferences = preferences,
        _clock = clock ?? DateTime.now;

  static const String _failuresKey = 'admin_pin_bf_failures';
  static const String _lockedUntilKey = 'admin_pin_bf_locked_until_ms';

  final SharedPreferences _preferences;
  final DateTime Function() _clock;

  final int maxFailures;
  final Duration lockoutDuration;

  ({bool blocked, int? retryAfterSeconds}) status() {
    final now = _clock();
    final lockedUntilMs = _preferences.getInt(_lockedUntilKey);
    if (lockedUntilMs != null) {
      final until = DateTime.fromMillisecondsSinceEpoch(lockedUntilMs);
      if (now.isBefore(until)) {
        final secs = until.difference(now).inSeconds + 1;
        return (blocked: true, retryAfterSeconds: secs.clamp(1, 86400));
      }
      _clearLockout();
    }
    return (blocked: false, retryAfterSeconds: null);
  }

  void recordFailure() {
    final st = status();
    if (st.blocked) {
      return;
    }
    final failures = (_preferences.getInt(_failuresKey) ?? 0) + 1;
    if (failures >= maxFailures) {
      final until = _clock().add(lockoutDuration);
      _preferences
        ..setInt(_lockedUntilKey, until.millisecondsSinceEpoch)
        ..setInt(_failuresKey, 0);
      return;
    }
    _preferences.setInt(_failuresKey, failures);
  }

  void recordSuccess() {
    _preferences
      ..remove(_failuresKey)
      ..remove(_lockedUntilKey);
  }

  void _clearLockout() {
    _preferences.remove(_lockedUntilKey);
    _preferences.remove(_failuresKey);
  }
}
