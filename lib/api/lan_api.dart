import 'dart:convert';
import 'dart:io';

import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/models/stamp_local_time.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/repositories/stamp_repository.dart';
import 'package:nfc_time_tracking/services/api_pairing_config_service.dart';
import 'package:nfc_time_tracking/services/lan_bearer_brute_force_guard.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

Router buildLanApiRouter({
  required StampRepository stampRepository,
  required EmployeeRepository employeeRepository,
  required ApiPairingConfigService pairingConfig,
}) {
  final router = Router();

  router.get('/health', (Request _) => Response.ok('ok'));

  router.get('/v1/stamps', (Request request) async {
    final all = await stampRepository.getAllStampEvents();

    final q = request.url.queryParameters;
    final employeeId = q['employeeId']?.trim();
    final from = _tryParseDateTime(q['from']);
    final to = _tryParseDateTime(q['to']);

    Iterable<dynamic> filtered = all;
    if (employeeId != null && employeeId.isNotEmpty) {
      filtered = filtered.where((e) => e.employeeId == employeeId);
    }
    if (from != null) {
      filtered = filtered.where((e) => !e.timestamp.isBefore(from));
    }
    if (to != null) {
      filtered = filtered.where((e) => !e.timestamp.isAfter(to));
    }

    final body = jsonEncode(filtered
        .map((e) => {
              'employeeId': e.employeeId,
              'timestamp': formatStampInstantIso8601(e),
              'timeZoneIana': e.capturedTimeZoneIana,
              'utcOffsetMinutes': e.capturedUtcOffsetMinutes,
            })
        .toList(growable: false));
    return Response.ok(body, headers: {'content-type': 'application/json'});
  });

  /// Batch-Sync: JSON-Array oder `{"stamps":[...]}`.
  ///
  /// Jedes Element: `employeeId` (string), `timestamp` (ISO-8601, UTC-Instant),
  /// optional `timeZoneIana`, optional `utcOffsetMinutes` (wie CSV-Export).
  /// Dedupe: [stampEventDedupeKey] — bereits vorhandene Paare werden übersprungen.
  router.post('/v1/stamps', (Request request) async {
    final payload = await request.readAsString();
    final rawList = _decodeStampSyncPayload(payload);
    if (rawList == null) {
      return Response(400, body: 'invalid_json', headers: {'content-type': 'text/plain'});
    }

    final parsed = <StampEvent>[];
    for (var i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is! Map) {
        return Response(400, body: 'invalid_stamp_at_$i', headers: {'content-type': 'text/plain'});
      }
      final stamp = _stampEventFromLanSyncJson(Map<String, dynamic>.from(item));
      if (stamp == null) {
        return Response(400, body: 'invalid_stamp_at_$i', headers: {'content-type': 'text/plain'});
      }
      parsed.add(stamp);
    }

    final inserted = await stampRepository.addStampEventsIfAbsent(parsed);
    final skipped = parsed.length - inserted;
    final body = jsonEncode({
      'inserted': inserted,
      'skipped': skipped,
    });
    return Response.ok(body, headers: {'content-type': 'application/json'});
  });

  router.get('/v1/employees', (Request _) async {
    final employees = await employeeRepository.getAllEmployees();
    final body = jsonEncode(
      employees
          .map((e) => {
                'id': e.id,
                'name': e.name,
                'nfcTagId': e.nfcTagId,
              })
          .toList(growable: false),
    );
    return Response.ok(body, headers: {'content-type': 'application/json'});
  });

  router.post('/v1/employee-ids', (Request request) async {
    final payload = await request.readAsString();
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) {
        return Response(400, body: 'invalid_json');
      }
      final id = decoded['id']?.toString().trim();
      if (id == null || id.isEmpty) return Response(400, body: 'missing_id');

      final nameOpt = decoded['name'];
      final name = nameOpt == null ? id : nameOpt.toString().trim();
      final nfcOpt = decoded['nfcTagId'];
      final nfcTagId = nfcOpt == null ? '' : nfcOpt.toString().trim();

      final existing = await employeeRepository.getEmployeeById(id);
      final incoming = Employee(id: id, name: name, nfcTagId: nfcTagId);

      if (existing != null) {
        if (existing.name == name && existing.nfcTagId == nfcTagId) {
          return Response.ok('unchanged', headers: {'content-type': 'text/plain'});
        }
        await employeeRepository.upsertEmployee(incoming);
        return Response.ok('ok', headers: {'content-type': 'text/plain'});
      }

      await employeeRepository.upsertEmployee(incoming);
      return Response(201, body: 'ok');
    } catch (_) {
      return Response(400, body: 'invalid_json');
    }
  });

  router.delete('/v1/employee-ids/<id>', (Request request, String id) async {
    final decoded = Uri.decodeComponent(id).trim();
    if (decoded.isEmpty) {
      return Response(400, body: 'missing_id', headers: {'content-type': 'text/plain'});
    }
    await employeeRepository.deleteEmployeeById(decoded);
    return Response(204);
  });

  router.get('/v1/auth/clients', (Request _) async {
    final clients = await pairingConfig.listClients();
    final body = jsonEncode(clients
        .map((c) => {
              'id': c.id,
              'label': c.label,
              'createdAtUtc': c.createdAtUtcIso,
              'revokedAtUtc': c.revokedAtUtcIso,
            })
        .toList(growable: false));
    return Response.ok(body, headers: {'content-type': 'application/json'});
  });

  return router;
}

/// Client-IP für Rate-Limit (nur bei `shelf_io`; sonst `"unknown"`).
String shelfLanClientIp(Request request) {
  final raw = request.context['shelf.io.connection_info'];
  if (raw is HttpConnectionInfo) {
    return raw.remoteAddress.address;
  }
  return 'unknown';
}

Middleware bearerAuth(
  ApiPairingConfigService pairingConfig,
  LanBearerBruteForceGuard bruteForceGuard,
) {
  return (Handler inner) {
    return (Request request) async {
      if (request.url.path.startsWith('v1/')) {
        final ip = shelfLanClientIp(request);
        final st = bruteForceGuard.status(ip);
        if (st.blocked) {
          return Response(
            429,
            body: 'too_many_requests',
            headers: {
              if (st.retryAfterSeconds != null) 'retry-after': '${st.retryAfterSeconds}',
            },
          );
        }

        final auth = request.headers['authorization'] ?? request.headers['Authorization'];
        final token = _extractBearer(auth);
        if (token == null || !await pairingConfig.isAuthorizedBearer(token)) {
          bruteForceGuard.recordFailure(ip);
          return Response(
            401,
            body: 'unauthorized',
            headers: {'www-authenticate': 'Bearer realm="lan-api"'},
          );
        }
        bruteForceGuard.recordSuccess(ip);
      }
      return inner(request);
    };
  };
}

List<dynamic>? _decodeStampSyncPayload(String payload) {
  try {
    final decoded = jsonDecode(payload);
    if (decoded is List<dynamic>) {
      return decoded;
    }
    if (decoded is Map) {
      final stamps = decoded['stamps'];
      if (stamps is List<dynamic>) {
        return stamps;
      }
    }
  } catch (_) {}
  return null;
}

/// Synct Stempelzeilen vom Zentralserver; [type] ist Platzhalter wie bei CSV-Import.
StampEvent? _stampEventFromLanSyncJson(Map<String, dynamic> map) {
  final employeeId = map['employeeId']?.toString().trim();
  if (employeeId == null || employeeId.isEmpty) {
    return null;
  }

  final tsRaw = map['timestamp']?.toString().trim();
  if (tsRaw == null || tsRaw.isEmpty) {
    return null;
  }
  final parsedTs = DateTime.tryParse(tsRaw);
  if (parsedTs == null) {
    return null;
  }
  final timestamp = parsedTs.toUtc();

  final ianaOpt = map['timeZoneIana'];
  final ianaRaw = ianaOpt == null ? '' : ianaOpt.toString().trim();
  final capturedTimeZoneIana = ianaRaw.isEmpty ? null : ianaRaw;

  final offOpt = map['utcOffsetMinutes'];
  int? capturedUtcOffsetMinutes;
  if (offOpt != null) {
    if (offOpt is! num) {
      return null;
    }
    final off = offOpt.round();
    if (off < stampMinUtcOffsetMinutes || off > stampMaxUtcOffsetMinutes) {
      return null;
    }
    capturedUtcOffsetMinutes = off;
  }

  return StampEvent(
    employeeId: employeeId,
    timestamp: timestamp,
    type: StampType.clockIn,
    capturedTimeZoneIana: capturedTimeZoneIana,
    capturedUtcOffsetMinutes: capturedUtcOffsetMinutes,
  );
}

DateTime? _tryParseDateTime(String? raw) {
  if (raw == null) return null;
  final s = raw.trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
}

String? _extractBearer(String? headerValue) {
  if (headerValue == null) return null;
  final v = headerValue.trim();
  if (v.length < 8) return null;
  if (!v.toLowerCase().startsWith('bearer ')) return null;
  final token = v.substring(7).trim();
  return token.isEmpty ? null : token;
}

