import 'package:nfc_time_tracking/models/employee.dart';

abstract class EmployeeRepository {
  Future<List<Employee>> getAllEmployees();
  Future<Employee?> getEmployeeByNfcTagId(String nfcTagId);
  Future<Employee?> getEmployeeById(String employeeId);
  Future<void> addEmployee(Employee employee);
  /// Legt an oder ersetzt die Zeile mit derselben [Employee.id] (LAN-API-Upsert).
  Future<void> upsertEmployee(Employee employee);

  /// Entfernt den Mitarbeiter mit [employeeId], falls vorhanden (idempotent).
  Future<void> deleteEmployeeById(String employeeId);
}
