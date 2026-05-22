import 'dart:io';

import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/repositories/csv_employee_repository.dart';
import 'package:nfc_time_tracking/repositories/csv_stamp_repository.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/repositories/stamp_repository.dart';
import 'package:nfc_time_tracking/services/admin_config_service.dart';
import 'package:nfc_time_tracking/services/admin_pin_brute_force_guard.dart';
import 'package:nfc_time_tracking/services/admin_pin_service.dart';
import 'package:nfc_time_tracking/services/api_pairing_config_service.dart';
import 'package:nfc_time_tracking/services/central_server_pairing_service.dart';
import 'package:nfc_time_tracking/services/csv_export_service.dart';
import 'package:nfc_time_tracking/services/lan_bearer_brute_force_guard.dart';
import 'package:nfc_time_tracking/services/lan_http_server_service.dart';
import 'package:nfc_time_tracking/services/nfc_service.dart';
import 'package:nfc_time_tracking/services/runtime_info_service.dart';
import 'package:nfc_time_tracking/services/secure_string_store.dart';
import 'package:nfc_time_tracking/services/storage_config_service.dart';
import 'package:nfc_time_tracking/services/stamp_service.dart';

final GetIt getIt = GetIt.instance;

Future<void> configureDependencies() async {
  if (getIt.isRegistered<EmployeeRepository>() ||
      getIt.isRegistered<StampRepository>() ||
      getIt.isRegistered<StampService>() ||
      getIt.isRegistered<NfcService>() ||
      getIt.isRegistered<ApiPairingConfigService>() ||
      getIt.isRegistered<CentralServerPairingService>() ||
      getIt.isRegistered<LanBearerBruteForceGuard>() ||
      getIt.isRegistered<LanHttpServerService>() ||
      getIt.isRegistered<CsvExportService>() ||
      getIt.isRegistered<AdminPinService>() ||
      getIt.isRegistered<StampBloc>()) {
    await getIt.reset();
  }

  final docsDir = await getApplicationDocumentsDirectory();
  final preferences = await SharedPreferences.getInstance();
  final secureStore = FlutterSecureStringStore();
  await secureStore.delete('lan_api_clients_v1');
  await preferences.remove('lan_api_clients_v1');

  final adminConfigService = AdminConfigService(
    preferences: preferences,
    secureStore: secureStore,
  );
  await adminConfigService.ensureLoaded();

  final adminPinBruteForceGuard = AdminPinBruteForceGuard(
    preferences: preferences,
  );
  final adminPinService = AdminPinService(
    preferences: preferences,
    secureStore: secureStore,
    bruteForceGuard: adminPinBruteForceGuard,
  );
  await adminPinService.ensureLoaded();

  final runtimeInfoService = RuntimeInfoService();
  final isEmulator = await runtimeInfoService.isAndroidEmulator();

  final storageConfigService = StorageConfigService(
    stampsFilePath: '${docsDir.path}/stamps.csv',
    usersFilePath: '${docsDir.path}/employees.csv',
  );

  final employeeRepository = CsvEmployeeRepository(
    fileProvider: () => File(storageConfigService.usersFilePath),
  );
  final stampRepository = CsvStampRepository(
    fileProvider: () => File(storageConfigService.stampsFilePath),
  );

  getIt.registerSingleton<EmployeeRepository>(employeeRepository);
  getIt.registerSingleton<StampRepository>(stampRepository);
  getIt.registerSingleton<NfcService>(NfcManagerService());
  getIt.registerSingleton<AdminConfigService>(adminConfigService);
  getIt.registerSingleton<AdminPinBruteForceGuard>(adminPinBruteForceGuard);
  getIt.registerSingleton<AdminPinService>(adminPinService);
  getIt.registerSingleton<ApiPairingConfigService>(
    ApiPairingConfigService(
      preferences: preferences,
      secureStore: secureStore,
    ),
  );
  getIt.registerSingleton<CentralServerPairingService>(CentralServerPairingService());
  getIt.registerSingleton<LanBearerBruteForceGuard>(LanBearerBruteForceGuard());
  getIt.registerSingleton<StorageConfigService>(storageConfigService);
  getIt.registerSingleton<CsvExportService>(
    CsvExportService(paths: storageConfigService),
  );
  getIt.registerSingleton<RuntimeInfoService>(runtimeInfoService);
  getIt.registerSingleton<StampService>(
    StampService(
      stampRepository: getIt<StampRepository>(),
      employeeRepository: employeeRepository,
    ),
  );
  getIt.registerSingleton<LanHttpServerService>(
    LanHttpServerService(
      stampRepository: getIt<StampRepository>(),
      employeeRepository: employeeRepository,
      pairingConfig: getIt<ApiPairingConfigService>(),
      bruteForceGuard: getIt<LanBearerBruteForceGuard>(),
    ),
  );
  getIt.registerFactory<StampBloc>(
    () => StampBloc(
      employeeRepository: getIt<EmployeeRepository>(),
      stampService: getIt<StampService>(),
      nfcService: getIt<NfcService>(),
      adminConfigService: getIt<AdminConfigService>(),
      adminPinService: getIt<AdminPinService>(),
      initialAdminUnlocked: isEmulator,
    ),
  );
}
