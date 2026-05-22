import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/repositories/csv_employee_repository.dart';
import 'package:nfc_time_tracking/repositories/csv_stamp_repository.dart';
import 'package:nfc_time_tracking/screens/scan_screen.dart';
import 'package:nfc_time_tracking/services/admin_config_service.dart';
import 'package:nfc_time_tracking/services/admin_pin_brute_force_guard.dart';
import 'package:nfc_time_tracking/services/admin_pin_service.dart';
import 'package:nfc_time_tracking/services/secure_string_store.dart';
import 'package:nfc_time_tracking/services/nfc_service.dart';
import 'package:nfc_time_tracking/services/stamp_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNfcService implements NfcService {
  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<void> startListening({
    required void Function(String p1) onTagDiscovered,
  }) async {}

  @override
  Future<void> stopListening() async {}
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('manual stamping writes a csv entry and returns to idle',
      (tester) async {
    final tempDir =
        await Directory.systemTemp.createTemp('nfc_time_tracking_int_');
    final employeesRepo =
        CsvEmployeeRepository(file: File('${tempDir.path}/employees.csv'));
    final stampsFile = File('${tempDir.path}/stamps.csv');
    final stampRepo = CsvStampRepository(file: stampsFile);
    final stampService = StampService(
      stampRepository: stampRepo,
      employeeRepository: employeesRepo,
    );
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final adminConfig = AdminConfigService(
      preferences: prefs,
      secureStore: InMemorySecureStringStore(),
    );
    await adminConfig.ensureLoaded();
    final adminPinGuard = AdminPinBruteForceGuard(preferences: prefs);
    final adminPinService = AdminPinService(
      preferences: prefs,
      secureStore: InMemorySecureStringStore(),
      bruteForceGuard: adminPinGuard,
    );
    await adminPinService.ensureLoaded();

    await employeesRepo.addEmployee(
      const Employee(id: 'emp-001', name: 'Max Mustermann', nfcTagId: 'A'),
    );

    final bloc = StampBloc(
      employeeRepository: employeesRepo,
      stampService: stampService,
      nfcService: _FakeNfcService(),
      adminConfigService: adminConfig,
      adminPinService: adminPinService,
      resetDelay: const Duration(milliseconds: 10),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: ScanScreen(
            loadEmployees: employeesRepo.getAllEmployees,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Manuell stempeln'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Max Mustermann'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Jetzt stempeln'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Max Mustermann eingestempelt'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 20));
    expect(
        find.text('NFC nicht verfuegbar - manuell stempeln'), findsOneWidget);

    final lines = await stampsFile.readAsLines();
    expect(lines.length, 2);
    expect(lines.first, CsvStampRepository.header);
    final cells = lines[1].split(';');
    expect(cells.length, 4);
    expect(cells.first, 'emp-001');
    expect(cells[1].endsWith('Z'), isTrue);
    expect(cells[2].isNotEmpty, isTrue);
    expect(int.tryParse(cells[3]), isNotNull);

    await bloc.close();
    await tempDir.delete(recursive: true);
  });
}
