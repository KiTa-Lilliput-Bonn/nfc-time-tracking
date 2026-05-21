import 'dart:convert';
import 'dart:io';

import 'package:nfc_time_tracking/models/device_pair_qr_payload.dart';

class DevicePairRegisterResult {
  const DevicePairRegisterResult({
    required this.clientId,
    required this.secret,
    required this.label,
  });

  final String clientId;
  final String secret;
  final String label;
}

class CentralServerPairingException implements Exception {
  CentralServerPairingException(this.message);

  final String message;

  @override
  String toString() => message;
}

typedef HttpClientFactory = HttpClient Function();

class CentralServerPairingService {
  CentralServerPairingService({
    HttpClientFactory? httpClientFactory,
    Duration? requestTimeout,
    bool validateServerBaseUrl = true,
  })  : _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _requestTimeout = requestTimeout ?? const Duration(seconds: 15),
        _validateServerBaseUrl = validateServerBaseUrl;

  final HttpClientFactory _httpClientFactory;
  final Duration _requestTimeout;
  final bool _validateServerBaseUrl;

  Future<DevicePairRegisterResult> registerWithServer({
    required DevicePairQrPayload qr,
    required String lanHost,
    required int lanPort,
  }) async {
    final host = lanHost.trim();
    if (host.isEmpty) {
      throw ArgumentError('LAN-IP konnte nicht ermittelt werden.');
    }
    if (lanPort < 1 || lanPort > 65535) {
      throw ArgumentError('Ungültiger LAN-Port.');
    }

    if (_validateServerBaseUrl) {
      DevicePairQrPayload.validateServerBaseUrl(qr.serverBaseUrl);
    }

    final base = qr.serverBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/api/v1/device/pair/register');
    final body = jsonEncode({'host': host, 'port': lanPort});

    final client = _httpClientFactory();
    try {
      final request = await client
          .postUrl(uri)
          .timeout(_requestTimeout, onTimeout: () {
        throw CentralServerPairingException(
          'Zentralserver nicht erreichbar (Timeout). WLAN und Server-URL prüfen.',
        );
      });
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${qr.token}');
      request.write(body);

      final response = await request.close().timeout(_requestTimeout, onTimeout: () {
        throw CentralServerPairingException(
          'Zentralserver nicht erreichbar (Timeout). WLAN und Server-URL prüfen.',
        );
      });
      final responseBody = await response.transform(utf8.decoder).join();

      if (response.statusCode == 200) {
        return _parseSuccess(responseBody, expectedClientId: qr.clientId);
      }
      throw _mapErrorStatus(response.statusCode, responseBody);
    } on CentralServerPairingException {
      rethrow;
    } on ArgumentError {
      rethrow;
    } on FormatException catch (e) {
      throw CentralServerPairingException(e.message);
    } on SocketException {
      throw CentralServerPairingException(
        'Zentralserver nicht erreichbar. WLAN, Server-URL und Firewall prüfen.',
      );
    } on HttpException catch (e) {
      throw CentralServerPairingException(
        'Verbindung zum Zentralserver fehlgeschlagen: ${e.message}',
      );
    } catch (e) {
      throw CentralServerPairingException(
        'Pairing fehlgeschlagen: $e',
      );
    } finally {
      client.close(force: true);
    }
  }

  DevicePairRegisterResult _parseSuccess(String body, {required String expectedClientId}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map) {
      throw CentralServerPairingException('Ungültige Server-Antwort.');
    }
    final clientId = decoded['client_id']?.toString().trim();
    final secret = decoded['secret']?.toString().trim();
    final label = decoded['label']?.toString().trim() ?? '';
    if (clientId == null || clientId.isEmpty || secret == null || secret.isEmpty) {
      throw CentralServerPairingException('Ungültige Server-Antwort.');
    }
    if (clientId != expectedClientId) {
      throw CentralServerPairingException(
        'Server client_id stimmt nicht mit QR überein.',
      );
    }
    return DevicePairRegisterResult(
      clientId: clientId,
      secret: secret,
      label: label,
    );
  }

  CentralServerPairingException _mapErrorStatus(int status, String body) {
    switch (status) {
      case 401:
        return CentralServerPairingException(
          'Pairing-Token ungültig oder abgelaufen. Neuen QR im Admin erzeugen.',
        );
      case 400:
        return CentralServerPairingException(
          'Host oder Port vom Server abgelehnt. LAN-API läuft und Port stimmen?',
        );
      case 409:
        return CentralServerPairingException(
          'QR wurde bereits verwendet. Neuen QR im Admin erzeugen.',
        );
      case 429:
        return CentralServerPairingException(
          'Zu viele Versuche — bitte später erneut.',
        );
      default:
        final hint = body.trim().isEmpty ? '' : ' ($body)';
        return CentralServerPairingException(
          'Pairing fehlgeschlagen (HTTP $status)$hint',
        );
    }
  }
}
