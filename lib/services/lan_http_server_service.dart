import 'dart:io';

import 'package:nfc_time_tracking/api/lan_api.dart';
import 'package:nfc_time_tracking/api/lan_cors.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/repositories/stamp_repository.dart';
import 'package:nfc_time_tracking/services/api_pairing_config_service.dart';
import 'package:nfc_time_tracking/services/lan_bearer_brute_force_guard.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

class LanHttpServerService {
  LanHttpServerService({
    required StampRepository stampRepository,
    required EmployeeRepository employeeRepository,
    required ApiPairingConfigService pairingConfig,
    required LanBearerBruteForceGuard bruteForceGuard,
  })  : _stampRepository = stampRepository,
        _employeeRepository = employeeRepository,
        _pairingConfig = pairingConfig,
        _bruteForceGuard = bruteForceGuard;

  final StampRepository _stampRepository;
  final EmployeeRepository _employeeRepository;
  final ApiPairingConfigService _pairingConfig;
  final LanBearerBruteForceGuard _bruteForceGuard;

  HttpServer? _server;

  bool get isRunning => _server != null;
  int? get boundPort => _server?.port;
  InternetAddress? get boundAddress => _server?.address;

  Future<void> start({int port = 8787}) async {
    if (_server != null) return;

    final Router router = buildLanApiRouter(
      stampRepository: _stampRepository,
      employeeRepository: _employeeRepository,
      pairingConfig: _pairingConfig,
    );

    final handler = Pipeline()
        .addMiddleware(lanApiCors())
        .addMiddleware(logRequests())
        .addMiddleware(bearerAuth(_pairingConfig, _bruteForceGuard))
        .addHandler(router.call);

    _server = await shelf_io.serve(
      handler,
      InternetAddress.anyIPv4,
      port,
      shared: true,
    );
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
    }
  }
}

