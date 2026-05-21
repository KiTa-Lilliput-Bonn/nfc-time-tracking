import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/services/stamp_type_derivation.dart';

void main() {
  test('derives clockIn/clockOut alternating per local day', () {
    final events = [
      StampEvent(employeeId: 'e1', timestamp: DateTime.parse('2026-01-01T08:00:00Z'), type: StampType.clockIn),
      StampEvent(employeeId: 'e1', timestamp: DateTime.parse('2026-01-01T12:00:00Z'), type: StampType.clockIn),
      StampEvent(employeeId: 'e1', timestamp: DateTime.parse('2026-01-01T16:00:00Z'), type: StampType.clockIn),
    ];

    final derived = deriveStampTypesLikeApp(events);
    expect(derived.map((e) => e.type).toList(), [StampType.clockIn, StampType.clockOut, StampType.clockIn]);
  });

  test('uses capturedUtcOffsetMinutes for local calendar day', () {
    final events = [
      StampEvent(
        employeeId: 'e1',
        timestamp: DateTime.parse('2026-01-01T22:00:00Z'),
        type: StampType.clockIn,
        capturedTimeZoneIana: 'Synthetic',
        capturedUtcOffsetMinutes: 180,
      ),
      StampEvent(
        employeeId: 'e1',
        timestamp: DateTime.parse('2026-01-01T23:00:00Z'),
        type: StampType.clockIn,
        capturedTimeZoneIana: 'Synthetic',
        capturedUtcOffsetMinutes: 180,
      ),
    ];

    final derived = deriveStampTypesLikeApp(events);
    expect(derived[0].type, StampType.clockIn);
    expect(derived[1].type, StampType.clockOut);
  });

  test('DerivedStampEvent toJson uses local wall time with offset when snapshot present', () {
    final d = DerivedStampEvent(
      employeeId: 'e1',
      timestamp: DateTime.parse('2026-01-01T08:00:00Z'),
      type: StampType.clockIn,
      capturedUtcOffsetMinutes: 60,
    );
    expect(d.toJson()['timestamp'], '2026-01-01T09:00:00.000+01:00');
  });

  test('DerivedStampEvent toJson uses Z when no offset snapshot', () {
    final d = DerivedStampEvent(
      employeeId: 'e1',
      timestamp: DateTime.parse('2026-01-01T08:00:00Z'),
      type: StampType.clockIn,
    );
    expect(d.toJson()['timestamp'], '2026-01-01T08:00:00.000Z');
  });
}
