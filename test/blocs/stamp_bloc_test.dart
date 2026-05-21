import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_event.dart';
import 'package:nfc_time_tracking/blocs/stamp_state.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart' as model;
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/services/admin_config_service.dart';
import 'package:nfc_time_tracking/services/nfc_service.dart';
import 'package:nfc_time_tracking/services/stamp_service.dart';

class _MockEmployeeRepository extends Mock implements EmployeeRepository {}

class _MockStampService extends Mock implements StampService {}

class _MockNfcService extends Mock implements NfcService {}

class _MockAdminConfigService extends Mock implements AdminConfigService {}

void main() {
  group('StampBloc', () {
    late _MockEmployeeRepository employeeRepository;
    late _MockStampService stampService;
    late _MockNfcService nfcService;
    late _MockAdminConfigService adminConfigService;

    setUp(() {
      employeeRepository = _MockEmployeeRepository();
      stampService = _MockStampService();
      nfcService = _MockNfcService();
      adminConfigService = _MockAdminConfigService();
      when(() => nfcService.stopListening()).thenAnswer((_) async {});
      when(() => adminConfigService.adminTagId).thenReturn(null);
    });

    test('initial state is StampIdle', () {
      final bloc = StampBloc(
        employeeRepository: employeeRepository,
        stampService: stampService,
        nfcService: nfcService,
        adminConfigService: adminConfigService,
      );
      expect(bloc.state, const StampIdle());
      bloc.close();
    });

    blocTest<StampBloc, StampState>(
      'initialize emits idle with nfcAvailable false when NFC is unavailable',
      build: () {
        when(() => nfcService.isAvailable()).thenAnswer((_) async => false);
        return StampBloc(
          employeeRepository: employeeRepository,
          stampService: stampService,
          nfcService: nfcService,
          adminConfigService: adminConfigService,
        );
      },
      act: (bloc) => bloc.initialize(),
      expect: () => [const StampIdle(nfcAvailable: false)],
    );

    blocTest<StampBloc, StampState>(
      'NfcTagScanned with known tag emits processing then success',
      build: () {
        when(() => employeeRepository.getEmployeeByNfcTagId('04:A2:F3:B1'))
            .thenAnswer(
          (_) async => const Employee(
            id: 'emp-001',
            name: 'Max Mustermann',
            nfcTagId: '04:A2:F3:B1',
          ),
        );
        when(() => stampService.stamp('emp-001')).thenAnswer(
          (_) async => model.StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
            type: model.StampType.clockIn,
          ),
        );
        return StampBloc(
          employeeRepository: employeeRepository,
          stampService: stampService,
          nfcService: nfcService,
          adminConfigService: adminConfigService,
          resetDelay: const Duration(milliseconds: 10),
        );
      },
      act: (bloc) => bloc.add(const NfcTagScanned('04:A2:F3:B1')),
      wait: const Duration(milliseconds: 30),
      expect: () => [
        const StampProcessing(),
        isA<StampSuccess>(),
        const StampIdle(),
      ],
    );

    blocTest<StampBloc, StampState>(
      'NfcTagScanned with unknown tag emits error then idle',
      build: () {
        when(() => employeeRepository.getEmployeeByNfcTagId('UNKNOWN'))
            .thenAnswer((_) async => null);
        return StampBloc(
          employeeRepository: employeeRepository,
          stampService: stampService,
          nfcService: nfcService,
          adminConfigService: adminConfigService,
          resetDelay: const Duration(milliseconds: 10),
        );
      },
      act: (bloc) => bloc.add(const NfcTagScanned('UNKNOWN')),
      wait: const Duration(milliseconds: 30),
      expect: () => [
        const StampProcessing(),
        const StampError('Unbekannter NFC-Tag.', unknownTagUid: 'UNKNOWN'),
        const StampIdle(),
      ],
    );

    blocTest<StampBloc, StampState>(
      'ManualStamp emits processing then success',
      build: () {
        when(() => employeeRepository.getEmployeeById('emp-001')).thenAnswer(
          (_) async => const Employee(
            id: 'emp-001',
            name: 'Max Mustermann',
            nfcTagId: '04:A2:F3:B1',
          ),
        );
        when(() => stampService.stamp('emp-001')).thenAnswer(
          (_) async => model.StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
            type: model.StampType.clockOut,
          ),
        );
        return StampBloc(
          employeeRepository: employeeRepository,
          stampService: stampService,
          nfcService: nfcService,
          adminConfigService: adminConfigService,
          resetDelay: const Duration(milliseconds: 10),
        );
      },
      act: (bloc) => bloc.add(const ManualStamp('emp-001')),
      wait: const Duration(milliseconds: 30),
      expect: () => [
        const StampProcessing(),
        isA<StampSuccess>(),
        const StampIdle(),
      ],
    );

    blocTest<StampBloc, StampState>(
      'rapid second scan of the same tag within cooldown is ignored',
      build: () {
        when(() => employeeRepository.getEmployeeByNfcTagId('04:A2:F3:B1'))
            .thenAnswer(
          (_) async => const Employee(
            id: 'emp-001',
            name: 'Max Mustermann',
            nfcTagId: '04:A2:F3:B1',
          ),
        );
        when(() => stampService.stamp('emp-001')).thenAnswer(
          (_) async => model.StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
            type: model.StampType.clockIn,
          ),
        );
        return StampBloc(
          employeeRepository: employeeRepository,
          stampService: stampService,
          nfcService: nfcService,
          adminConfigService: adminConfigService,
          resetDelay: const Duration(milliseconds: 10),
          scanCooldown: const Duration(seconds: 5),
        );
      },
      act: (bloc) async {
        bloc.add(const NfcTagScanned('04:A2:F3:B1'));
        await Future<void>.delayed(const Duration(milliseconds: 5));
        bloc.add(const NfcTagScanned('04:A2:F3:B1'));
      },
      wait: const Duration(milliseconds: 30),
      expect: () => [
        const StampProcessing(),
        isA<StampSuccess>(),
        const StampIdle(),
      ],
      verify: (_) {
        verify(() => stampService.stamp('emp-001')).called(1);
      },
    );

    blocTest<StampBloc, StampState>(
      'second scan of the same tag after cooldown expired is processed again',
      build: () {
        when(() => employeeRepository.getEmployeeByNfcTagId('04:A2:F3:B1'))
            .thenAnswer(
          (_) async => const Employee(
            id: 'emp-001',
            name: 'Max Mustermann',
            nfcTagId: '04:A2:F3:B1',
          ),
        );
        when(() => stampService.stamp('emp-001')).thenAnswer(
          (_) async => model.StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
            type: model.StampType.clockIn,
          ),
        );
        return StampBloc(
          employeeRepository: employeeRepository,
          stampService: stampService,
          nfcService: nfcService,
          adminConfigService: adminConfigService,
          resetDelay: const Duration(milliseconds: 10),
          scanCooldown: const Duration(milliseconds: 1),
        );
      },
      act: (bloc) async {
        bloc.add(const NfcTagScanned('04:A2:F3:B1'));
        await Future<void>.delayed(const Duration(milliseconds: 30));
        bloc.add(const NfcTagScanned('04:A2:F3:B1'));
      },
      wait: const Duration(milliseconds: 60),
      expect: () => [
        const StampProcessing(),
        isA<StampSuccess>(),
        const StampIdle(),
        const StampProcessing(),
        isA<StampSuccess>(),
        const StampIdle(),
      ],
      verify: (_) {
        verify(() => stampService.stamp('emp-001')).called(2);
      },
    );

    blocTest<StampBloc, StampState>(
      'scanning admin tag unlocks admin mode and returns to idle',
      build: () {
        when(() => adminConfigService.adminTagId).thenReturn('04:AA:BB:CC');
        return StampBloc(
          employeeRepository: employeeRepository,
          stampService: stampService,
          nfcService: nfcService,
          adminConfigService: adminConfigService,
          resetDelay: const Duration(milliseconds: 10),
        );
      },
      act: (bloc) => bloc.add(const NfcTagScanned('04:AA:BB:CC')),
      wait: const Duration(milliseconds: 30),
      expect: () => [
        const StampError('Admin-Modus aktiviert.'),
        const StampIdle(adminModeEnabled: true, adminTagConfigured: true),
      ],
    );

    test(
      'admin auto-lock uses calendar time when clock jumps before CheckAdmin',
      () async {
        when(() => adminConfigService.adminTagId).thenReturn('04:AA:BB:CC');
        var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
        final bloc = StampBloc(
          employeeRepository: employeeRepository,
          stampService: stampService,
          nfcService: nfcService,
          adminConfigService: adminConfigService,
          resetDelay: const Duration(milliseconds: 10),
          adminAutoLockDelay: const Duration(minutes: 5),
          clock: () => now,
        );
        bloc.add(const NfcTagScanned('04:AA:BB:CC'));
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(
          bloc.state,
          const StampIdle(adminModeEnabled: true, adminTagConfigured: true),
        );
        now = DateTime.utc(2026, 1, 1, 12, 5, 1);
        bloc.add(const CheckAdminAutoLockDeadline());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(
          bloc.state,
          const StampIdle(adminModeEnabled: false, adminTagConfigured: true),
        );
        await bloc.close();
      },
    );

    test(
      'NfcTagScanned locks admin first if calendar deadline already passed',
      () async {
        when(() => adminConfigService.adminTagId).thenReturn('04:AA:BB:CC');
        when(() => employeeRepository.getEmployeeByNfcTagId('04:A2:F3:B1'))
            .thenAnswer(
          (_) async => const Employee(
            id: 'emp-001',
            name: 'Max Mustermann',
            nfcTagId: '04:A2:F3:B1',
          ),
        );
        when(() => stampService.stamp('emp-001')).thenAnswer(
          (_) async => model.StampEvent(
            employeeId: 'emp-001',
            timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
            type: model.StampType.clockIn,
          ),
        );
        var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
        final bloc = StampBloc(
          employeeRepository: employeeRepository,
          stampService: stampService,
          nfcService: nfcService,
          adminConfigService: adminConfigService,
          resetDelay: const Duration(milliseconds: 10),
          scanCooldown: const Duration(milliseconds: 1),
          adminAutoLockDelay: const Duration(minutes: 5),
          clock: () => now,
        );
        bloc.add(const NfcTagScanned('04:AA:BB:CC'));
        await Future<void>.delayed(const Duration(milliseconds: 30));
        now = DateTime.utc(2026, 1, 1, 12, 6, 0);
        bloc.add(const NfcTagScanned('04:A2:F3:B1'));
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(
          bloc.state,
          const StampIdle(adminModeEnabled: false, adminTagConfigured: true),
        );
        verify(() => stampService.stamp('emp-001')).called(1);
        await bloc.close();
      },
    );
  });
}
