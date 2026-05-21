import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/services/storage_config_service.dart';

void main() {
  group('StorageConfigService', () {
    test('holds fixed csv paths', () {
      const service = StorageConfigService(
        stampsFilePath: '/app/docs/stamps.csv',
        usersFilePath: '/app/docs/employees.csv',
      );
      expect(service.stampsFilePath, '/app/docs/stamps.csv');
      expect(service.usersFilePath, '/app/docs/employees.csv');
    });
  });
}
