import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/api/lan_api.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/repositories/stamp_repository.dart';
import 'package:nfc_time_tracking/services/api_pairing_config_service.dart';
import 'package:nfc_time_tracking/services/lan_bearer_brute_force_guard.dart';
import 'package:nfc_time_tracking/services/secure_string_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shelf/shelf.dart';

class _FakeStampRepo implements StampRepository {
  _FakeStampRepo(this.events);
  final List<StampEvent> events;

  @override
  Future<void> addStampEvent(StampEvent event) async => throw UnimplementedError();

  @override
  Future<int> addStampEventsIfAbsent(List<StampEvent> events) async => throw UnimplementedError();

  @override
  Future<List<StampEvent>> getAllStampEvents() async => events;

  @override
  Future<StampEvent?> getLastStampEvent(String employeeId) async => throw UnimplementedError();

  @override
  Future<List<StampEvent>> getStampEventsForEmployee(String employeeId) async => throw UnimplementedError();
}

/// Wie [CsvStampRepository.addStampEventsIfAbsent]: mutable Liste + Dedupe.
class _SyncFakeStampRepo implements StampRepository {
  _SyncFakeStampRepo(List<StampEvent> backing) : _events = backing;

  final List<StampEvent> _events;

  @override
  Future<void> addStampEvent(StampEvent event) async => throw UnimplementedError();

  @override
  Future<int> addStampEventsIfAbsent(List<StampEvent> incoming) async {
    final keys = <String>{
      for (final e in _events) stampEventDedupeKey(e.employeeId, e.timestamp),
    };
    var inserted = 0;
    for (final e in incoming) {
      final k = stampEventDedupeKey(e.employeeId, e.timestamp);
      if (keys.contains(k)) {
        continue;
      }
      keys.add(k);
      _events.add(e);
      inserted++;
    }
    return inserted;
  }

  @override
  Future<List<StampEvent>> getAllStampEvents() async => List<StampEvent>.from(_events);

  @override
  Future<StampEvent?> getLastStampEvent(String employeeId) async => throw UnimplementedError();

  @override
  Future<List<StampEvent>> getStampEventsForEmployee(String employeeId) async => throw UnimplementedError();
}

ApiPairingConfigService _pairing(SharedPreferences prefs) {
  return ApiPairingConfigService(
    preferences: prefs,
    secureStore: InMemorySecureStringStore(),
  );
}

class _FakeEmployeeRepo implements EmployeeRepository {
  _FakeEmployeeRepo(this._employees);

  final List<Employee> _employees;

  @override
  Future<void> addEmployee(Employee employee) async {
    _employees.add(employee);
  }

  @override
  Future<void> upsertEmployee(Employee employee) async {
    final i = _employees.indexWhere((e) => e.id == employee.id);
    if (i >= 0) {
      _employees[i] = employee;
    } else {
      _employees.add(employee);
    }
  }

  @override
  Future<List<Employee>> getAllEmployees() async =>
      List<Employee>.from(_employees);

  @override
  Future<Employee?> getEmployeeById(String employeeId) async {
    for (final e in _employees) {
      if (e.id == employeeId) return e;
    }
    return null;
  }

  @override
  Future<Employee?> getEmployeeByNfcTagId(String nfcTagId) async {
    final needle = nfcTagId.trim().toUpperCase();
    for (final e in _employees) {
      if (e.nfcTagId.trim().toUpperCase() == needle) return e;
    }
    return null;
  }

  @override
  Future<void> deleteEmployeeById(String employeeId) async {
    _employees.removeWhere((e) => e.id == employeeId);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('unauthorized /v1/stamps returns 401', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    final repo = _FakeStampRepo([]);
    final employees = _FakeEmployeeRepo(<Employee>[]);

    final router = buildLanApiRouter(
      stampRepository: repo,
      employeeRepository: employees,
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request('GET', Uri.parse('http://localhost/v1/stamps')));
    expect(res.statusCode, 401);
  });

  test('authorized /v1/stamps returns filtered results', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final repo = _FakeStampRepo([
      StampEvent(employeeId: 'e1', timestamp: DateTime.parse('2026-01-01T08:00:00Z'), type: StampType.clockIn),
      StampEvent(employeeId: 'e2', timestamp: DateTime.parse('2026-01-01T09:00:00Z'), type: StampType.clockIn),
    ]);

    final router = buildLanApiRouter(
      stampRepository: repo,
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final req = Request(
      'GET',
      Uri.parse('http://localhost/v1/stamps?employeeId=e1'),
      headers: {'authorization': 'Bearer s'},
    );
    final res = await handler(req);
    expect(res.statusCode, 200);
    final body = await res.readAsString();
    final decoded = jsonDecode(body) as List;
    expect(decoded.length, 1);
    expect(decoded.first['employeeId'], 'e1');
    expect(decoded.first['timestamp'], '2026-01-01T08:00:00.000Z');
    expect(decoded.first['timeZoneIana'], isNull);
    expect(decoded.first['utcOffsetMinutes'], isNull);
  });

  test('authorized /v1/stamps includes timezone snapshot when present', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final repo = _FakeStampRepo([
      StampEvent(
        employeeId: 'e1',
        timestamp: DateTime.parse('2026-01-01T08:00:00Z'),
        type: StampType.clockIn,
        capturedTimeZoneIana: 'Europe/Berlin',
        capturedUtcOffsetMinutes: 60,
      ),
    ]);

    final router = buildLanApiRouter(
      stampRepository: repo,
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final req = Request(
      'GET',
      Uri.parse('http://localhost/v1/stamps'),
      headers: {'authorization': 'Bearer s'},
    );
    final res = await handler(req);
    expect(res.statusCode, 200);
    final body = await res.readAsString();
    final decoded = jsonDecode(body) as List;
    expect(decoded.first['timeZoneIana'], 'Europe/Berlin');
    expect(decoded.first['utcOffsetMinutes'], 60);
    expect(decoded.first['timestamp'], '2026-01-01T09:00:00.000+01:00');
  });

  test('unauthorized GET /v1/employees returns 401', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request('GET', Uri.parse('http://localhost/v1/employees')));
    expect(res.statusCode, 401);
  });

  test('authorized GET /v1/employees returns full records', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <Employee>[
      const Employee(id: 'a', name: 'A', nfcTagId: '1'),
      const Employee(id: 'b', name: 'B', nfcTagId: '2'),
    ];
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(backing),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'GET',
      Uri.parse('http://localhost/v1/employees'),
      headers: {'authorization': 'Bearer s'},
    ));
    expect(res.statusCode, 200);
    final decoded = jsonDecode(await res.readAsString()) as List;
    expect(decoded.length, 2);
    expect(decoded.first['id'], 'a');
    expect(decoded.first['nfcTagId'], '1');
  });

  test('POST /v1/employee-ids creates employee then GET lists record', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <Employee>[
      const Employee(id: 'x', name: 'X', nfcTagId: ''),
    ];
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(backing),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final postRes = await handler(Request(
      'POST',
      Uri.parse('http://localhost/v1/employee-ids'),
      headers: {'authorization': 'Bearer s', 'content-type': 'application/json'},
      body: jsonEncode({'id': 'new-1'}),
    ));
    expect(postRes.statusCode, 201);
    expect(await postRes.readAsString(), 'ok');

    final getRes = await handler(Request(
      'GET',
      Uri.parse('http://localhost/v1/employees'),
      headers: {'authorization': 'Bearer s'},
    ));
    final list = jsonDecode(await getRes.readAsString()) as List;
    expect(list.map((e) => (e as Map)['id']).toSet(), containsAll(<String>['x', 'new-1']));
  });

  test('POST /v1/employee-ids upserts existing id returns 200', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <Employee>[
      const Employee(id: 'dup', name: 'D', nfcTagId: 'OLD'),
    ];
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(backing),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'POST',
      Uri.parse('http://localhost/v1/employee-ids'),
      headers: {'authorization': 'Bearer s', 'content-type': 'application/json'},
      body: jsonEncode({'id': 'dup', 'name': 'D2', 'nfcTagId': 'NEW'}),
    ));
    expect(res.statusCode, 200);
    expect(await res.readAsString(), 'ok');
    expect(backing.single.nfcTagId, 'NEW');
    expect(backing.single.name, 'D2');
  });

  test('POST /v1/employee-ids identical to stored returns 200 unchanged', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <Employee>[
      const Employee(id: 'same', name: 'S', nfcTagId: 'T'),
    ];
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(backing),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'POST',
      Uri.parse('http://localhost/v1/employee-ids'),
      headers: {'authorization': 'Bearer s', 'content-type': 'application/json'},
      body: jsonEncode({'id': 'same', 'name': 'S', 'nfcTagId': 'T'}),
    ));
    expect(res.statusCode, 200);
    expect(await res.readAsString(), 'unchanged');
  });

  test('POST /v1/employee-ids accepts id containing semicolon (CSV-quoted)', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <Employee>[];
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(backing),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'POST',
      Uri.parse('http://localhost/v1/employee-ids'),
      headers: {'authorization': 'Bearer s', 'content-type': 'application/json'},
      body: jsonEncode({'id': 'bad;id', 'name': 'N'}),
    ));
    expect(res.statusCode, 201);

    expect(backing.any((e) => e.id == 'bad;id' && e.name == 'N'), isTrue);
  });

  test('unauthorized DELETE /v1/employee-ids/<id> returns 401', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'DELETE',
      Uri.parse('http://localhost/v1/employee-ids/x'),
    ));
    expect(res.statusCode, 401);
  });

  test('DELETE /v1/employee-ids/<id> removes employee and is idempotent', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <Employee>[
      const Employee(id: 'keep', name: 'K', nfcTagId: '1'),
      const Employee(id: 'gone', name: 'G', nfcTagId: '2'),
    ];
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(backing),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final first = await handler(Request(
      'DELETE',
      Uri.parse('http://localhost/v1/employee-ids/gone'),
      headers: {'authorization': 'Bearer s'},
    ));
    expect(first.statusCode, 204);
    expect(await first.readAsString(), isEmpty);
    expect(backing.map((e) => e.id).toList(), ['keep']);

    final second = await handler(Request(
      'DELETE',
      Uri.parse('http://localhost/v1/employee-ids/gone'),
      headers: {'authorization': 'Bearer s'},
    ));
    expect(second.statusCode, 204);

    final third = await handler(Request(
      'DELETE',
      Uri.parse('http://localhost/v1/employee-ids/never'),
      headers: {'authorization': 'Bearer s'},
    ));
    expect(third.statusCode, 204);
  });

  test('DELETE /v1/employee-ids/<id> accepts URL-encoded id', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <Employee>[
      const Employee(id: 'bad;id', name: 'N', nfcTagId: ''),
    ];
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(backing),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'DELETE',
      Uri.parse('http://localhost/v1/employee-ids/${Uri.encodeComponent('bad;id')}'),
      headers: {'authorization': 'Bearer s'},
    ));
    expect(res.statusCode, 204);
    expect(backing, isEmpty);
  });

  test('DELETE /v1/employee-ids/<id> returns 400 when id empty after trim', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'DELETE',
      Uri.parse('http://localhost/v1/employee-ids/${Uri.encodeComponent('  ')}'),
      headers: {'authorization': 'Bearer s'},
    ));
    expect(res.statusCode, 400);
  });

  test('unauthorized POST /v1/stamps returns 401', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    final router = buildLanApiRouter(
      stampRepository: _SyncFakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'POST',
      Uri.parse('http://localhost/v1/stamps'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode([]),
    ));
    expect(res.statusCode, 401);
  });

  test('POST /v1/stamps empty array returns inserted 0', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <StampEvent>[];
    final router = buildLanApiRouter(
      stampRepository: _SyncFakeStampRepo(backing),
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'POST',
      Uri.parse('http://localhost/v1/stamps'),
      headers: {'authorization': 'Bearer s', 'content-type': 'application/json'},
      body: jsonEncode([]),
    ));
    expect(res.statusCode, 200);
    final decoded = jsonDecode(await res.readAsString()) as Map;
    expect(decoded['inserted'], 0);
    expect(decoded['skipped'], 0);
    expect(backing, isEmpty);
  });

  test('POST /v1/stamps accepts stamps wrapper and inserts', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <StampEvent>[];
    final router = buildLanApiRouter(
      stampRepository: _SyncFakeStampRepo(backing),
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'POST',
      Uri.parse('http://localhost/v1/stamps'),
      headers: {'authorization': 'Bearer s', 'content-type': 'application/json'},
      body: jsonEncode({
        'stamps': [
          {
            'employeeId': 'e1',
            'timestamp': '2026-06-01T10:00:00.000Z',
            'timeZoneIana': 'Europe/Berlin',
            'utcOffsetMinutes': 120,
          },
        ],
      }),
    ));
    expect(res.statusCode, 200);
    final decoded = jsonDecode(await res.readAsString()) as Map;
    expect(decoded['inserted'], 1);
    expect(decoded['skipped'], 0);
    expect(backing.length, 1);
    expect(backing.single.employeeId, 'e1');
    expect(backing.single.timestamp, DateTime.parse('2026-06-01T10:00:00.000Z').toUtc());
    expect(backing.single.capturedTimeZoneIana, 'Europe/Berlin');
    expect(backing.single.capturedUtcOffsetMinutes, 120);
  });

  test('POST /v1/stamps skips duplicate dedupe key', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final existing = StampEvent(
      employeeId: 'e1',
      timestamp: DateTime.parse('2026-06-01T10:00:00.000Z'),
      type: StampType.clockIn,
    );
    final backing = <StampEvent>[existing];
    final router = buildLanApiRouter(
      stampRepository: _SyncFakeStampRepo(backing),
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'POST',
      Uri.parse('http://localhost/v1/stamps'),
      headers: {'authorization': 'Bearer s', 'content-type': 'application/json'},
      body: jsonEncode([
        {
          'employeeId': 'e1',
          'timestamp': '2026-06-01T10:00:00.000Z',
        },
        {
          'employeeId': 'e2',
          'timestamp': '2026-06-01T11:00:00.000Z',
        },
      ]),
    ));
    expect(res.statusCode, 200);
    final decoded = jsonDecode(await res.readAsString()) as Map;
    expect(decoded['inserted'], 1);
    expect(decoded['skipped'], 1);
    expect(backing.length, 2);
    expect(backing.any((e) => e.employeeId == 'e2'), isTrue);
  });

  test('POST /v1/stamps rejects invalid utcOffsetMinutes', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    await pairing.addClient(secret: 's', label: 'pc');

    final backing = <StampEvent>[];
    final router = buildLanApiRouter(
      stampRepository: _SyncFakeStampRepo(backing),
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, LanBearerBruteForceGuard())).addHandler(router.call);

    final res = await handler(Request(
      'POST',
      Uri.parse('http://localhost/v1/stamps'),
      headers: {'authorization': 'Bearer s', 'content-type': 'application/json'},
      body: jsonEncode([
        {
          'employeeId': 'e1',
          'timestamp': '2026-06-01T10:00:00.000Z',
          'utcOffsetMinutes': 99999,
        },
      ]),
    ));
    expect(res.statusCode, 400);
    expect(backing, isEmpty);
  });

  test('returns 429 after repeated unauthorized requests', () async {
    final prefs = await SharedPreferences.getInstance();
    final pairing = _pairing(prefs);
    final guard = LanBearerBruteForceGuard(maxFailures: 3);
    final router = buildLanApiRouter(
      stampRepository: _FakeStampRepo([]),
      employeeRepository: _FakeEmployeeRepo(<Employee>[]),
      pairingConfig: pairing,
    );
    final handler = Pipeline().addMiddleware(bearerAuth(pairing, guard)).addHandler(router.call);

    for (var i = 0; i < 3; i++) {
      final res = await handler(Request('GET', Uri.parse('http://localhost/v1/stamps')));
      expect(res.statusCode, 401);
    }
    final blocked = await handler(Request('GET', Uri.parse('http://localhost/v1/stamps')));
    expect(blocked.statusCode, 429);
    expect(blocked.headers['retry-after'], isNotNull);
  });
}
