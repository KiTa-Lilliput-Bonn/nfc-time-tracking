import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/models/device_pair_qr_payload.dart';
import 'package:nfc_time_tracking/services/central_server_pairing_service.dart';

void main() {
  const clientId = '0123456789abcdef0123456789abcdef';
  final qr = DevicePairQrPayload(
    token: 'temp-pair-token',
    clientId: clientId,
    label: 'Test',
    serverBaseUrl: 'http://127.0.0.1:0', // replaced per test server
  );

  group('CentralServerPairingService', () {
    late HttpServer httpServer;
    late String baseUrl;
    int statusCode = 200;
    String responseBody = '';

    setUp(() async {
      httpServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://${httpServer.address.host}:${httpServer.port}';
      httpServer.listen((request) async {
        if (request.method != 'POST' ||
            request.uri.path != '/api/v1/device/pair/register') {
          request.response.statusCode = 404;
          await request.response.close();
          return;
        }
        final auth = request.headers.value(HttpHeaders.authorizationHeader);
        expect(auth, 'Bearer temp-pair-token');

        final body = await utf8.decoder.bind(request).join();
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        expect(decoded['host'], '192.168.1.42');
        expect(decoded['port'], 8787);

        request.response.statusCode = statusCode;
        request.response.headers.contentType = ContentType.json;
        request.response.write(responseBody);
        await request.response.close();
      });
    });

    tearDown(() async {
      await httpServer.close(force: true);
    });

    CentralServerPairingService newService() => CentralServerPairingService(
          validateServerBaseUrl: false,
        );

    DevicePairQrPayload qrForServer() => DevicePairQrPayload(
          token: qr.token,
          clientId: qr.clientId,
          label: qr.label,
          serverBaseUrl: baseUrl,
        );

    test('registerWithServer happy path', () async {
      statusCode = 200;
      responseBody = jsonEncode({
        'client_id': clientId,
        'secret': 'permanent-secret',
        'label': 'Server Label',
      });

      final result = await newService().registerWithServer(
        qr: qrForServer(),
        lanHost: '192.168.1.42',
        lanPort: 8787,
      );

      expect(result.clientId, clientId);
      expect(result.secret, 'permanent-secret');
      expect(result.label, 'Server Label');
    });

    test('maps 401 to user message', () async {
      statusCode = 401;
      responseBody = '';

      expect(
        () => newService().registerWithServer(
          qr: qrForServer(),
          lanHost: '192.168.1.42',
          lanPort: 8787,
        ),
        throwsA(
          isA<CentralServerPairingException>().having(
            (e) => e.message,
            'message',
            contains('Token'),
          ),
        ),
      );
    });

    test('maps 409 to user message', () async {
      statusCode = 409;
      responseBody = '';

      expect(
        () => newService().registerWithServer(
          qr: qrForServer(),
          lanHost: '192.168.1.42',
          lanPort: 8787,
        ),
        throwsA(
          isA<CentralServerPairingException>().having(
            (e) => e.message,
            'message',
            contains('bereits verwendet'),
          ),
        ),
      );
    });

    test('maps 429 to user message', () async {
      statusCode = 429;
      responseBody = '';

      expect(
        () => newService().registerWithServer(
          qr: qrForServer(),
          lanHost: '192.168.1.42',
          lanPort: 8787,
        ),
        throwsA(
          isA<CentralServerPairingException>().having(
            (e) => e.message,
            'message',
            contains('Zu viele'),
          ),
        ),
      );
    });

    test('rejects client_id mismatch in response', () async {
      statusCode = 200;
      responseBody = jsonEncode({
        'client_id': 'wrong-id',
        'secret': 's',
        'label': '',
      });

      expect(
        () => newService().registerWithServer(
          qr: qrForServer(),
          lanHost: '192.168.1.42',
          lanPort: 8787,
        ),
        throwsA(isA<CentralServerPairingException>()),
      );
    });
  });
}
