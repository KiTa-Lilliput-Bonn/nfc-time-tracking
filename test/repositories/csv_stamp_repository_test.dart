import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/repositories/csv_stamp_repository.dart';

void main() {
  group('CsvStampRepository', () {
    late Directory tempDir;
    late File csvFile;
    late CsvStampRepository repository;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('stamp_repo_test_');
      csvFile = File('${tempDir.path}/stamps.csv');
      repository = CsvStampRepository(file: csvFile);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('writes header automatically for a new file', () async {
      await repository.addStampEvent(
        StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
          type: StampType.clockIn,
        ),
      );

      final lines = await csvFile.readAsLines();
      expect(lines.first, CsvStampRepository.header);
    });

    test('adds stamp event as csv row', () async {
      await repository.addStampEvent(
        StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
          type: StampType.clockIn,
        ),
      );

      final lines = await csvFile.readAsLines();
      expect(lines.length, 2);
      expect(lines[1], 'emp-001;2026-03-08T08:00:00.000Z;;');
    });

    test('returns empty list if file does not exist', () async {
      if (await csvFile.exists()) {
        await csvFile.delete();
      }

      expect(await repository.getAllStampEvents(), isEmpty);
    });

    test('returns all stamp events and skips header', () async {
      await repository.addStampEvent(
        StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
          type: StampType.clockIn,
        ),
      );
      await repository.addStampEvent(
        StampEvent(
          employeeId: 'emp-002',
          timestamp: DateTime.parse('2026-03-08T09:00:00Z'),
          type: StampType.clockOut,
        ),
      );

      final events = await repository.getAllStampEvents();
      expect(events.length, 2);
      expect(events.first.employeeId, 'emp-001');
      expect(events.last.employeeId, 'emp-002');
    });

    test('skips legacy four-column header line when reading', () async {
      await csvFile.writeAsString(
        '${CsvStampRepository.legacyFourColumnHeader}\n'
        'emp-001;2026-03-08T08:00:00.000Z;;\n',
      );

      final events = await repository.getAllStampEvents();
      expect(events.length, 1);
      expect(events.single.employeeId, 'emp-001');
    });

    test('skips malformed csv rows when reading', () async {
      await csvFile.writeAsString(
        '${CsvStampRepository.header}\n'
        'emp-001;2026-03-08T08:00:00.000Z;Europe/Berlin;60\n'
        'this is not a valid row\n'
        'emp-002;2026-03-08T09:00:00.000Z;;\n',
      );

      final events = await repository.getAllStampEvents();
      expect(events.length, 2);
      expect(events.map((e) => e.employeeId).toList(), ['emp-001', 'emp-002']);
    });

    test('filters events by employee id', () async {
      await repository.addStampEvent(
        StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
          type: StampType.clockIn,
        ),
      );
      await repository.addStampEvent(
        StampEvent(
          employeeId: 'emp-002',
          timestamp: DateTime.parse('2026-03-08T09:00:00Z'),
          type: StampType.clockOut,
        ),
      );
      await repository.addStampEvent(
        StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.parse('2026-03-08T17:00:00Z'),
          type: StampType.clockOut,
        ),
      );

      final events = await repository.getStampEventsForEmployee('emp-001');
      expect(events.length, 2);
      expect(events[0].employeeId, 'emp-001');
      expect(events[1].employeeId, 'emp-001');
    });

    test('returns last event for an employee', () async {
      await repository.addStampEvent(
        StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
          type: StampType.clockIn,
        ),
      );
      await repository.addStampEvent(
        StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.parse('2026-03-08T17:00:00Z'),
          type: StampType.clockOut,
        ),
      );

      final last = await repository.getLastStampEvent('emp-001');
      expect(last, isNotNull);
      expect(last!.employeeId, 'emp-001');
      expect(last.timestamp, DateTime.parse('2026-03-08T17:00:00.000Z'));
    });

    test('addStampEventsIfAbsent inserts only new dedupe keys', () async {
      final ts = DateTime.parse('2026-03-08T08:00:00.000Z');
      await repository.addStampEvent(
        StampEvent(employeeId: 'emp-001', timestamp: ts, type: StampType.clockIn),
      );

      final n = await repository.addStampEventsIfAbsent([
        StampEvent(employeeId: 'emp-001', timestamp: ts, type: StampType.clockIn),
        StampEvent(
          employeeId: 'emp-002',
          timestamp: DateTime.parse('2026-03-08T09:00:00.000Z'),
          type: StampType.clockIn,
        ),
      ]);
      expect(n, 1);

      final all = await repository.getAllStampEvents();
      expect(all.length, 2);
    });

    test('addStampEventsIfAbsent returns 0 for empty input', () async {
      expect(await repository.addStampEventsIfAbsent([]), 0);
    });
  });
}
