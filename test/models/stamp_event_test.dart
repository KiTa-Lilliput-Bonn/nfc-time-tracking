import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';

void main() {
  group('StampEvent', () {
    test('is created with employeeId, timestamp and type', () {
      final timestamp = DateTime.parse('2026-03-08T14:30:00Z');
      final event = StampEvent(
        employeeId: 'emp-001',
        timestamp: timestamp,
        type: StampType.clockIn,
      );

      expect(event.employeeId, 'emp-001');
      expect(event.timestamp, timestamp);
      expect(event.type, StampType.clockIn);
      expect(event.capturedTimeZoneIana, isNull);
      expect(event.capturedUtcOffsetMinutes, isNull);
    });

    test('toCsvRow uses four columns; omits snapshot when null', () {
      final timestamp = DateTime.parse('2026-03-08T14:30:00Z');
      final event = StampEvent(
        employeeId: 'emp-001',
        timestamp: timestamp,
        type: StampType.clockIn,
      );

      expect(
        event.toCsvRow(),
        'emp-001;2026-03-08T14:30:00.000Z;;',
      );
    });

    test('toCsvRow includes snapshot fields when set', () {
      final timestamp = DateTime.parse('2026-03-08T14:30:00Z');
      final event = StampEvent(
        employeeId: 'emp-001',
        timestamp: timestamp,
        type: StampType.clockIn,
        capturedTimeZoneIana: 'Europe/Berlin',
        capturedUtcOffsetMinutes: 120,
      );

      expect(
        event.toCsvRow(),
        'emp-001;2026-03-08T16:30:00.000+02:00;Europe/Berlin;120',
      );
    });

    test('fromCsvRow parses legacy two-column row', () {
      final event = StampEvent.fromCsvRow(
        'emp-002;2026-03-08T15:00:00.000Z',
      );

      expect(event.employeeId, 'emp-002');
      expect(event.timestamp, DateTime.parse('2026-03-08T15:00:00.000Z'));
      expect(event.capturedTimeZoneIana, isNull);
      expect(event.capturedUtcOffsetMinutes, isNull);
      expect(event.type, StampType.clockIn);
    });

    test('fromCsvRow parses four-column row', () {
      final event = StampEvent.fromCsvRow(
        'emp-002;2026-03-08T15:00:00.000Z;Europe/Berlin;60',
      );

      expect(event.employeeId, 'emp-002');
      expect(event.timestamp, DateTime.parse('2026-03-08T15:00:00.000Z'));
      expect(event.capturedTimeZoneIana, 'Europe/Berlin');
      expect(event.capturedUtcOffsetMinutes, 60);
    });

    test('fromCsvRow parses four-column row with offset in timestamp string', () {
      final event = StampEvent.fromCsvRow(
        'emp-002;2026-03-08T16:00:00.000+01:00;Europe/Berlin;60',
      );

      expect(event.employeeId, 'emp-002');
      expect(event.timestamp, DateTime.parse('2026-03-08T15:00:00.000Z'));
      expect(event.capturedTimeZoneIana, 'Europe/Berlin');
      expect(event.capturedUtcOffsetMinutes, 60);
    });

    test('fromCsvRow accepts empty snapshot columns as null', () {
      final event = StampEvent.fromCsvRow(
        'emp-002;2026-03-08T15:00:00.000Z;;',
      );
      expect(event.capturedTimeZoneIana, isNull);
      expect(event.capturedUtcOffsetMinutes, isNull);
    });

    test('fromCsvRow rejects invalid column count', () {
      expect(
        () => StampEvent.fromCsvRow('a;b;c'),
        throwsFormatException,
      );
    });

    test('toCsvRow/fromCsvRow roundtrip with reserved characters', () {
      final ts = DateTime.parse('2026-03-08T14:30:00Z');
      final original = StampEvent(
        employeeId: 'emp;x',
        timestamp: ts,
        type: StampType.clockIn,
        capturedTimeZoneIana: 'Zone/A;B',
        capturedUtcOffsetMinutes: 60,
      );
      final row = original.toCsvRow();
      final parsed = StampEvent.fromCsvRow(row);
      expect(parsed.employeeId, 'emp;x');
      expect(parsed.timestamp, ts);
      expect(parsed.capturedTimeZoneIana, 'Zone/A;B');
      expect(parsed.capturedUtcOffsetMinutes, 60);
      expect(row, contains('2026-03-08T15:30:00.000+01:00'));
    });

    test('fromCsvRow rejects invalid offset', () {
      expect(
        () => StampEvent.fromCsvRow(
          'emp;2026-03-08T15:00:00.000Z;Europe/Berlin;x',
        ),
        throwsFormatException,
      );
      expect(
        () => StampEvent.fromCsvRow(
          'emp;2026-03-08T15:00:00.000Z;Europe/Berlin;9000',
        ),
        throwsFormatException,
      );
    });

    test('supports equatable value equality', () {
      final timestamp = DateTime.parse('2026-03-08T14:30:00Z');
      final a = StampEvent(
        employeeId: 'emp-001',
        timestamp: timestamp,
        type: StampType.clockIn,
        capturedTimeZoneIana: 'Europe/Berlin',
        capturedUtcOffsetMinutes: 60,
      );
      final b = StampEvent(
        employeeId: 'emp-001',
        timestamp: timestamp,
        type: StampType.clockIn,
        capturedTimeZoneIana: 'Europe/Berlin',
        capturedUtcOffsetMinutes: 60,
      );

      expect(a, b);
    });
  });
}
