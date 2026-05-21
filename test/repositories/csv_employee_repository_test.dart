import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/repositories/csv_employee_repository.dart';

void main() {
  group('CsvEmployeeRepository', () {
    late Directory tempDir;
    late File csvFile;
    late CsvEmployeeRepository repository;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('employee_repo_test_');
      csvFile = File('${tempDir.path}/employees.csv');
      repository = CsvEmployeeRepository(file: csvFile);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('adds employee as csv row', () async {
      await repository.addEmployee(
        const Employee(
          id: 'emp-001',
          name: 'Max Mustermann',
          nfcTagId: '04:A2:F3:B1',
        ),
      );

      final lines = await csvFile.readAsLines();
      expect(lines.first, CsvEmployeeRepository.header);
      expect(lines[1], 'emp-001;Max Mustermann;04:A2:F3:B1');
    });

    test('returns all employees and skips header', () async {
      await repository.addEmployee(
        const Employee(
          id: 'emp-001',
          name: 'Max Mustermann',
          nfcTagId: '04:A2:F3:B1',
        ),
      );
      await repository.addEmployee(
        const Employee(
          id: 'emp-002',
          name: 'Erika Musterfrau',
          nfcTagId: '04:B7:C2:D4',
        ),
      );

      final employees = await repository.getAllEmployees();
      expect(employees.length, 2);
      expect(employees.first.name, 'Max Mustermann');
      expect(employees.last.name, 'Erika Musterfrau');
    });

    test('returns employee by nfc tag id', () async {
      await repository.addEmployee(
        const Employee(
          id: 'emp-001',
          name: 'Max Mustermann',
          nfcTagId: '04:A2:F3:B1',
        ),
      );

      final employee = await repository.getEmployeeByNfcTagId('04:A2:F3:B1');
      expect(employee, isNotNull);
      expect(employee!.id, 'emp-001');
    });

    test('matches nfc tag id case-insensitively', () async {
      await repository.addEmployee(
        const Employee(
          id: 'emp-001',
          name: 'Max Mustermann',
          nfcTagId: '04:A2:F3:B1',
        ),
      );

      final employee = await repository.getEmployeeByNfcTagId('04:a2:f3:b1');
      expect(employee, isNotNull);
      expect(employee!.id, 'emp-001');
    });

    test('returns null for unknown nfc tag id', () async {
      await repository.addEmployee(
        const Employee(
          id: 'emp-001',
          name: 'Max Mustermann',
          nfcTagId: '04:A2:F3:B1',
        ),
      );

      final employee = await repository.getEmployeeByNfcTagId('UNKNOWN');
      expect(employee, isNull);
    });

    test('uses dynamic fileProvider path', () async {
      var activePath = '${tempDir.path}/employees_a.csv';
      final dynamicRepository = CsvEmployeeRepository(
        fileProvider: () => File(activePath),
      );

      await dynamicRepository.addEmployee(
        const Employee(
          id: 'emp-001',
          name: 'Max Mustermann',
          nfcTagId: '04:A2:F3:B1',
        ),
      );

      activePath = '${tempDir.path}/employees_b.csv';
      await dynamicRepository.addEmployee(
        const Employee(
          id: 'emp-002',
          name: 'Erika Musterfrau',
          nfcTagId: '04:B7:C2:D4',
        ),
      );

      final fileAEmployees = await CsvEmployeeRepository(
        file: File('${tempDir.path}/employees_a.csv'),
      ).getAllEmployees();
      final fileBEmployees = await CsvEmployeeRepository(
        file: File('${tempDir.path}/employees_b.csv'),
      ).getAllEmployees();

      expect(fileAEmployees.map((e) => e.id).toList(), ['emp-001']);
      expect(fileBEmployees.map((e) => e.id).toList(), ['emp-002']);
    });

    test('upsert replaces existing row by id', () async {
      await repository.addEmployee(
        const Employee(id: '1', name: 'Old', nfcTagId: 'AAA'),
      );
      await repository.upsertEmployee(
        const Employee(id: '1', name: 'New', nfcTagId: 'BBB'),
      );
      final employees = await repository.getAllEmployees();
      expect(employees.length, 1);
      expect(employees.single.name, 'New');
      expect(employees.single.nfcTagId, 'BBB');
    });

    test('upsert appends when id is new', () async {
      await repository.addEmployee(
        const Employee(id: '1', name: 'A', nfcTagId: 'x'),
      );
      await repository.upsertEmployee(
        const Employee(id: '2', name: 'B', nfcTagId: 'y'),
      );
      final employees = await repository.getAllEmployees();
      expect(employees.length, 2);
      expect(employees.map((e) => e.id).toList(), ['1', '2']);
    });

    test('deleteEmployeeById removes row and preserves others', () async {
      await repository.addEmployee(const Employee(id: '1', name: 'A', nfcTagId: 'x'));
      await repository.addEmployee(const Employee(id: '2', name: 'B', nfcTagId: 'y'));
      await repository.deleteEmployeeById('1');
      final employees = await repository.getAllEmployees();
      expect(employees.map((e) => e.id).toList(), ['2']);
      final lines = await csvFile.readAsLines();
      expect(lines.first, CsvEmployeeRepository.header);
      expect(lines.length, 2);
    });

    test('deleteEmployeeById when id missing is no-op', () async {
      await repository.addEmployee(const Employee(id: '1', name: 'A', nfcTagId: 'x'));
      final before = await csvFile.readAsString();
      await repository.deleteEmployeeById('missing');
      expect(await csvFile.readAsString(), before);
    });

    test('deleteEmployeeById on last row leaves header only', () async {
      await repository.addEmployee(const Employee(id: 'only', name: 'O', nfcTagId: 'z'));
      await repository.deleteEmployeeById('only');
      expect(await repository.getAllEmployees(), isEmpty);
      final lines = await csvFile.readAsLines();
      expect(lines, [CsvEmployeeRepository.header]);
    });
  });
}
