import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/models/stamp_local_time.dart';

class DerivedStampEvent {
  const DerivedStampEvent({
    required this.employeeId,
    required this.timestamp,
    required this.type,
    this.capturedTimeZoneIana,
    this.capturedUtcOffsetMinutes,
  });

  final String employeeId;
  final DateTime timestamp;
  final StampType type;
  final String? capturedTimeZoneIana;
  final int? capturedUtcOffsetMinutes;

  Map<String, Object?> toJson() => {
        'employeeId': employeeId,
        'timestamp': formatInstantIso8601ForExport(
          timestamp,
          capturedUtcOffsetMinutes,
        ),
        'type': type.name,
        'timeZoneIana': capturedTimeZoneIana,
        'utcOffsetMinutes': capturedUtcOffsetMinutes,
      };
}

/// Leitet Ein/Aus-Stempel pro Mitarbeiter und lokalem Kalendertag ab.
///
/// Entspricht der Logik in `StampService.stamp`: pro lokalem Tag zählt die App
/// die bisherigen Stempel und toggelt dann (0->clockIn, 1->clockOut, ...).
List<DerivedStampEvent> deriveStampTypesLikeApp(List<StampEvent> rawEvents) {
  final sorted = [...rawEvents]..sort((a, b) => a.timestamp.compareTo(b.timestamp));

  final Map<String, Map<_LocalDayKey, int>> dayCountsByEmployee = {};
  final List<DerivedStampEvent> out = [];

  for (final e in sorted) {
    final employeeMap = dayCountsByEmployee.putIfAbsent(e.employeeId, () => {});
    final local = stampLocalWallClock(e);
    final key = _LocalDayKey(local.year, local.month, local.day);
    final count = employeeMap[key] ?? 0;
    final derivedType = (count % 2 == 0) ? StampType.clockIn : StampType.clockOut;
    employeeMap[key] = count + 1;

    out.add(DerivedStampEvent(
      employeeId: e.employeeId,
      timestamp: e.timestamp,
      type: derivedType,
      capturedTimeZoneIana: e.capturedTimeZoneIana,
      capturedUtcOffsetMinutes: e.capturedUtcOffsetMinutes,
    ));
  }

  return out;
}

class _LocalDayKey {
  const _LocalDayKey(this.year, this.month, this.day);
  final int year;
  final int month;
  final int day;

  @override
  bool operator ==(Object other) =>
      other is _LocalDayKey && other.year == year && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);
}
