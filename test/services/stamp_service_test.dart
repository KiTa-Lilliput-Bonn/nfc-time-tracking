import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/repositories/stamp_repository.dart';
import 'package:nfc_time_tracking/services/stamp_service.dart';

class _MockStampRepository extends Mock implements StampRepository {}

class _MockEmployeeRepository extends Mock implements EmployeeRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(
      StampEvent(
        employeeId: 'fallback',
        timestamp: DateTime.utc(2000),
        type: StampType.clockIn,
      ),
    );
  });

  group('StampService', () {
    late _MockStampRepository repository;
    late _MockEmployeeRepository employeeRepository;
    late DateTime fixedNow;
    late StampService service;

    setUp(() {
      repository = _MockStampRepository();
      employeeRepository = _MockEmployeeRepository();
      when(() => employeeRepository.getAllEmployees())
          .thenAnswer((_) async => <Employee>[]);
      fixedNow = DateTime.parse('2026-03-08T08:00:00Z');
      service = StampService(
        stampRepository: repository,
        employeeRepository: employeeRepository,
        now: () => fixedNow,
        localTimeZone: () async => 'Europe/Berlin',
      );
    });

    test('creates clockIn when no previous event exists', () async {
      when(() => repository.getStampEventsForEmployee('emp-001'))
          .thenAnswer((_) async => <StampEvent>[]);
      when(() => repository.addStampEvent(any())).thenAnswer((_) async {});

      final created = await service.stamp('emp-001');

      expect(created.type, StampType.clockIn);
      expect(created.employeeId, 'emp-001');
      expect(created.timestamp, fixedNow.toUtc());
      expect(created.capturedTimeZoneIana, 'Europe/Berlin');
      expect(created.capturedUtcOffsetMinutes, fixedNow.timeZoneOffset.inMinutes);
      verify(() => repository.addStampEvent(created)).called(1);
    });

    test('still stamps when timezone lookup fails', () async {
      final flaky = StampService(
        stampRepository: repository,
        employeeRepository: employeeRepository,
        now: () => fixedNow,
        localTimeZone: () async => throw StateError('no tz'),
      );
      when(() => repository.getStampEventsForEmployee('emp-001'))
          .thenAnswer((_) async => <StampEvent>[]);
      when(() => repository.addStampEvent(any())).thenAnswer((_) async {});

      final created = await flaky.stamp('emp-001');

      expect(created.capturedTimeZoneIana, '');
      verify(() => repository.addStampEvent(created)).called(1);
    });

    test('creates clockOut when there is 1 stamp already today', () async {
      when(() => repository.getStampEventsForEmployee('emp-001')).thenAnswer(
        (_) async => <StampEvent>[
          StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.parse('2026-03-08T07:00:00Z'),
            type: StampType.clockIn,
          ),
        ],
      );
      when(() => repository.addStampEvent(any())).thenAnswer((_) async {});

      final created = await service.stamp('emp-001');

      expect(created.type, StampType.clockOut);
    });

    test('creates clockIn when there are 2 stamps already today', () async {
      when(() => repository.getStampEventsForEmployee('emp-001')).thenAnswer(
        (_) async => <StampEvent>[
          StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.parse('2026-03-08T06:00:00Z'),
            type: StampType.clockIn,
          ),
          StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.parse('2026-03-08T07:00:00Z'),
            type: StampType.clockOut,
          ),
        ],
      );
      when(() => repository.addStampEvent(any())).thenAnswer((_) async {});

      final created = await service.stamp('emp-001');

      expect(created.type, StampType.clockIn);
    });

    test('ignores stamps from previous local days when determining parity', () async {
      // fixedNow ist 2026-03-08; ein Event am Vortag darf nicht zählen.
      when(() => repository.getStampEventsForEmployee('emp-001')).thenAnswer(
        (_) async => <StampEvent>[
          StampEvent(
            employeeId: 'emp-001',
            // 2026-03-07T00:30Z ist in Deutschland sicher noch der 07.03. lokal.
            timestamp: DateTime.parse('2026-03-07T00:30:00Z'),
            type: StampType.clockIn,
          ),
        ],
      );
      when(() => repository.addStampEvent(any())).thenAnswer((_) async {});

      final created = await service.stamp('emp-001');

      expect(created.type, StampType.clockIn);
    });

    test(
      'reconcileEndOfDayClockOuts adds clockOut at 23:59 for incomplete past local day',
      () async {
        final yesterdayIn = StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.utc(2026, 3, 8, 12, 0),
          type: StampType.clockIn,
          capturedUtcOffsetMinutes: 0,
        );
        final events = <StampEvent>[yesterdayIn];
        when(() => employeeRepository.getAllEmployees()).thenAnswer(
          (_) async => const [
            Employee(id: 'emp-001', name: 'A', nfcTagId: '1'),
          ],
        );
        when(() => repository.getAllStampEvents()).thenAnswer((_) async => events);
        when(() => repository.addStampEvent(any())).thenAnswer((inv) async {
          events.add(inv.positionalArguments[0] as StampEvent);
        });

        final svc = StampService(
          stampRepository: repository,
          employeeRepository: employeeRepository,
          now: () => DateTime(2026, 3, 9, 12, 0),
          localTimeZone: () async => 'UTC',
        );

        await svc.reconcileEndOfDayClockOuts();

        expect(events.length, 2);
        expect(events.last.type, StampType.clockOut);
        final wallEnd = DateTime(2026, 3, 8, 23, 59, 59);
        expect(events.last.timestamp, wallEnd.toUtc());
        expect(
          events.last.capturedUtcOffsetMinutes,
          wallEnd.timeZoneOffset.inMinutes,
        );
      },
    );

    test(
      'reconcileEndOfDayClockOuts does nothing when past day has even stamp count',
      () async {
        final events = <StampEvent>[
          StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.utc(2026, 3, 8, 8, 0),
            type: StampType.clockIn,
            capturedUtcOffsetMinutes: 0,
          ),
          StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.utc(2026, 3, 8, 17, 0),
            type: StampType.clockOut,
            capturedUtcOffsetMinutes: 0,
          ),
        ];
        when(() => employeeRepository.getAllEmployees()).thenAnswer(
          (_) async => const [
            Employee(id: 'emp-001', name: 'A', nfcTagId: '1'),
          ],
        );
        when(() => repository.getAllStampEvents()).thenAnswer((_) async => events);

        final svc = StampService(
          stampRepository: repository,
          employeeRepository: employeeRepository,
          now: () => DateTime(2026, 3, 9, 12, 0),
          localTimeZone: () async => 'UTC',
        );

        await svc.reconcileEndOfDayClockOuts();

        verifyNever(() => repository.addStampEvent(any()));
      },
    );

    test(
      'reconcileEndOfDayClockOuts skips today when odd count is only on current day',
      () async {
        final events = <StampEvent>[
          StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.utc(2026, 3, 9, 8, 0),
            type: StampType.clockIn,
            capturedUtcOffsetMinutes: 0,
          ),
        ];
        when(() => employeeRepository.getAllEmployees()).thenAnswer(
          (_) async => const [
            Employee(id: 'emp-001', name: 'A', nfcTagId: '1'),
          ],
        );
        when(() => repository.getAllStampEvents()).thenAnswer((_) async => events);

        final svc = StampService(
          stampRepository: repository,
          employeeRepository: employeeRepository,
          now: () => DateTime(2026, 3, 9, 18, 0),
          localTimeZone: () async => 'UTC',
        );

        await svc.reconcileEndOfDayClockOuts();

        verifyNever(() => repository.addStampEvent(any()));
      },
    );

    test(
      'reconcileEndOfDayClockOuts is idempotent when run twice',
      () async {
        final yesterdayIn = StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.utc(2026, 3, 8, 12, 0),
          type: StampType.clockIn,
          capturedUtcOffsetMinutes: 0,
        );
        final events = <StampEvent>[yesterdayIn];
        when(() => employeeRepository.getAllEmployees()).thenAnswer(
          (_) async => const [
            Employee(id: 'emp-001', name: 'A', nfcTagId: '1'),
          ],
        );
        when(() => repository.getAllStampEvents()).thenAnswer((_) async => events);
        when(() => repository.addStampEvent(any())).thenAnswer((inv) async {
          events.add(inv.positionalArguments[0] as StampEvent);
        });

        final svc = StampService(
          stampRepository: repository,
          employeeRepository: employeeRepository,
          now: () => DateTime(2026, 3, 9, 12, 0),
          localTimeZone: () async => 'UTC',
        );

        await svc.reconcileEndOfDayClockOuts();
        await svc.reconcileEndOfDayClockOuts();

        verify(() => repository.addStampEvent(any())).called(1);
      },
    );
  });
}
