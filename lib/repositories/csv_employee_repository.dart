import 'dart:io';

import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';

class CsvEmployeeRepository implements EmployeeRepository {
  CsvEmployeeRepository({
    File? file,
    File Function()? fileProvider,
    this.maxWriteRetries = 1,
  })  : _file = file,
        _fileProvider = fileProvider {
    if (_file == null && _fileProvider == null) {
      throw ArgumentError('Either file or fileProvider must be provided.');
    }
  }

  static const String header = 'id;name;nfcTagId';

  final File? _file;
  final File Function()? _fileProvider;
  final int maxWriteRetries;

  File get _resolvedFile => _fileProvider?.call() ?? _file!;

  @override
  Future<void> addEmployee(Employee employee) async {
    await _withWriteRetry(() async {
      await _ensureHeader();
      await _resolvedFile.writeAsString(
        '${employee.toCsvRow()}\n',
        mode: FileMode.append,
        flush: true,
      );
    });
  }

  @override
  Future<void> upsertEmployee(Employee employee) async {
    await _withWriteRetry(() async {
      await _ensureHeader();
      final employees = await getAllEmployees();
      final next = <Employee>[...employees];
      final i = next.indexWhere((e) => e.id == employee.id);
      if (i >= 0) {
        next[i] = employee;
      } else {
        next.add(employee);
      }
      final buf = StringBuffer('$header\n');
      for (final e in next) {
        buf.writeln(e.toCsvRow());
      }
      await _resolvedFile.writeAsString(buf.toString(), flush: true);
    });
  }

  @override
  Future<void> deleteEmployeeById(String employeeId) async {
    await _withWriteRetry(() async {
      await _ensureHeader();
      final employees = await getAllEmployees();
      final next = employees.where((e) => e.id != employeeId).toList();
      if (next.length == employees.length) {
        return;
      }
      final buf = StringBuffer('$header\n');
      for (final e in next) {
        buf.writeln(e.toCsvRow());
      }
      await _resolvedFile.writeAsString(buf.toString(), flush: true);
    });
  }

  @override
  Future<List<Employee>> getAllEmployees() async {
    final file = _resolvedFile;
    if (!await file.exists()) {
      return [];
    }
    final lines = await file.readAsLines();
    final dataLines = lines.where((line) => line.trim().isNotEmpty).where(
          (line) => line.trim() != header,
        );
    return dataLines.map(Employee.fromCsvRow).toList();
  }

  @override
  Future<Employee?> getEmployeeByNfcTagId(String nfcTagId) async {
    final needle = nfcTagId.trim().toUpperCase();
    final employees = await getAllEmployees();
    for (final employee in employees) {
      if (employee.nfcTagId.trim().toUpperCase() == needle) {
        return employee;
      }
    }
    return null;
  }

  @override
  Future<Employee?> getEmployeeById(String employeeId) async {
    final employees = await getAllEmployees();
    for (final employee in employees) {
      if (employee.id == employeeId) {
        return employee;
      }
    }
    return null;
  }

  Future<void> _ensureHeader() async {
    final file = _resolvedFile;
    if (!await file.exists()) {
      await file.create(recursive: true);
      await file.writeAsString('$header\n', flush: true);
      return;
    }

    final current = await file.readAsString();
    if (current.trim().isEmpty) {
      await file.writeAsString('$header\n', flush: true);
    }
  }

  Future<void> _withWriteRetry(Future<void> Function() action) async {
    Object? lastError;
    for (var attempt = 0; attempt <= maxWriteRetries; attempt++) {
      try {
        await action();
        return;
      } on FileSystemException catch (error) {
        lastError = error;
      }
    }
    throw lastError is Exception
        ? lastError
        : FileSystemException('Unknown write failure');
  }
}
