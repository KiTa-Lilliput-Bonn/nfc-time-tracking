import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/models/employee.dart';

void main() {
  group('Employee', () {
    test('is created with id, name and nfcTagId', () {
      const employee = Employee(
        id: 'emp-001',
        name: 'Max Mustermann',
        nfcTagId: '04:A2:F3:B1',
      );

      expect(employee.id, 'emp-001');
      expect(employee.name, 'Max Mustermann');
      expect(employee.nfcTagId, '04:A2:F3:B1');
    });

    test('toCsvRow returns semicolon separated row', () {
      const employee = Employee(
        id: 'emp-001',
        name: 'Max Mustermann',
        nfcTagId: '04:A2:F3:B1',
      );

      expect(employee.toCsvRow(), 'emp-001;Max Mustermann;04:A2:F3:B1');
    });

    test('fromCsvRow parses a csv row correctly', () {
      final employee = Employee.fromCsvRow('emp-002;Erika Musterfrau;04:B7:C2:D4');

      expect(
        employee,
        const Employee(
          id: 'emp-002',
          name: 'Erika Musterfrau',
          nfcTagId: '04:B7:C2:D4',
        ),
      );
    });

    test('toCsvRow/fromCsvRow roundtrip with semicolon in name', () {
      const original = Employee(
        id: 'emp-003',
        name: 'Mustermann; GmbH',
        nfcTagId: '04:AA:BB:CC',
      );
      final row = original.toCsvRow();
      expect(row, contains('"Mustermann; GmbH"'));
      expect(Employee.fromCsvRow(row), original);
    });

    test('supports equatable value equality', () {
      const a = Employee(
        id: 'emp-001',
        name: 'Max Mustermann',
        nfcTagId: '04:A2:F3:B1',
      );
      const b = Employee(
        id: 'emp-001',
        name: 'Max Mustermann',
        nfcTagId: '04:A2:F3:B1',
      );

      expect(a, b);
    });
  });
}
