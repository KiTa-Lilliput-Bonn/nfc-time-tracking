/// Schützt die LAN-Bearer-Auth vor Rate-Limit / Credential-Stuffing im lokalen Netz.
///
/// Nach [maxFailures] fehlgeschlagenen Versuchen pro Client-IP: [lockoutDuration] Sperre.
/// Erfolgreiche Authentifizierung setzt den Zähler für diese IP zurück.
class LanBearerBruteForceGuard {
  LanBearerBruteForceGuard({
    DateTime Function()? clock,
    this.maxFailures = 10,
    this.lockoutDuration = const Duration(minutes: 15),
  }) : _clock = clock ?? DateTime.now;

  /// Maximale fehlgeschlagene Bearer-Versuche bevor die IP gesperrt wird.
  final int maxFailures;

  /// Dauer der Sperre nach Überschreiten von [maxFailures].
  final Duration lockoutDuration;

  final DateTime Function() _clock;

  final Map<String, _IpEntry> _entries = {};

  ({bool blocked, int? retryAfterSeconds}) status(String ip) {
    final now = _clock();
    final e = _entries[ip];
    if (e == null) {
      return (blocked: false, retryAfterSeconds: null);
    }
    final until = e.lockedUntil;
    if (until != null && now.isBefore(until)) {
      final secs = until.difference(now).inSeconds + 1;
      return (blocked: true, retryAfterSeconds: secs.clamp(1, 86400));
    }
    if (until != null && !now.isBefore(until)) {
      e
        ..lockedUntil = null
        ..failures = 0;
    }
    return (blocked: false, retryAfterSeconds: null);
  }

  void recordFailure(String ip) {
    final now = _clock();
    final e = _entries.putIfAbsent(ip, _IpEntry.new);
    final until = e.lockedUntil;
    if (until != null && now.isBefore(until)) {
      return;
    }
    e.failures++;
    if (e.failures >= maxFailures) {
      e.lockedUntil = now.add(lockoutDuration);
      e.failures = 0;
    }
  }

  void recordSuccess(String ip) {
    _entries.remove(ip);
  }
}

class _IpEntry {
  int failures = 0;
  DateTime? lockedUntil;
}
