import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/services/admin_pin_brute_force_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('locks out after maxFailures and persists across instances', () {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
    final prefs = SharedPreferences.getInstance();

    Future<AdminPinBruteForceGuard> guard() async {
      return AdminPinBruteForceGuard(
        preferences: await prefs,
        clock: () => now,
        maxFailures: 3,
        lockoutDuration: const Duration(minutes: 15),
      );
    }

    return guard().then((g1) async {
      expect(g1.status().blocked, isFalse);
      g1.recordFailure();
      g1.recordFailure();
      expect(g1.status().blocked, isFalse);
      g1.recordFailure();
      final locked = g1.status();
      expect(locked.blocked, isTrue);
      expect(locked.retryAfterSeconds, isNotNull);

      final g2 = await guard();
      expect(g2.status().blocked, isTrue);

      now = now.add(const Duration(minutes: 16));
      final g3 = await guard();
      expect(g3.status().blocked, isFalse);
    });
  });

  test('recordSuccess clears failures and lockout', () async {
    SharedPreferences.setMockInitialValues({});
    final g = AdminPinBruteForceGuard(
      preferences: await SharedPreferences.getInstance(),
      maxFailures: 2,
      lockoutDuration: const Duration(minutes: 15),
    );
    g.recordFailure();
    g.recordFailure();
    expect(g.status().blocked, isTrue);
    g.recordSuccess();
    expect(g.status().blocked, isFalse);
  });
}
