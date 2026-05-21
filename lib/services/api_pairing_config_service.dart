import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:nfc_time_tracking/crypto/argon2_phc.dart';
import 'package:nfc_time_tracking/services/secure_string_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiPairedClient {
  const ApiPairedClient({
    required this.id,
    required this.label,
    required this.secretHashPhc,
    required this.createdAtUtcIso,
    this.revokedAtUtcIso,
  });

  final String id;
  final String label;

  /// PHC-String (`$argon2id$v=19$m=...,t=...,p=4$...$...`).
  final String secretHashPhc;
  final String createdAtUtcIso;
  final String? revokedAtUtcIso;

  bool get isRevoked => revokedAtUtcIso != null;

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'secretHashPhc': secretHashPhc,
        'createdAtUtc': createdAtUtcIso,
        'revokedAtUtc': revokedAtUtcIso,
      };

  factory ApiPairedClient.fromJson(Map<String, Object?> json) {
    final id = (json['id'] as String?)?.trim();
    final label = (json['label'] as String?)?.trim() ?? '';
    final phc = (json['secretHashPhc'] as String?)?.trim();
    final createdAtUtc = (json['createdAtUtc'] as String?)?.trim();
    if (id == null || id.isEmpty) throw const FormatException('Invalid client id');
    if (phc == null || phc.isEmpty) throw const FormatException('Invalid client secretHashPhc');
    if (createdAtUtc == null || createdAtUtc.isEmpty) {
      throw const FormatException('Invalid client createdAtUtc');
    }
    final revokedAtUtc = (json['revokedAtUtc'] as String?)?.trim();
    return ApiPairedClient(
      id: id,
      label: label,
      secretHashPhc: phc,
      createdAtUtcIso: createdAtUtc,
      revokedAtUtcIso: (revokedAtUtc == null || revokedAtUtc.isEmpty) ? null : revokedAtUtc,
    );
  }
}

class ApiPairingConfigService {
  ApiPairingConfigService({
    required SharedPreferences preferences,
    required SecureStringStore secureStore,
    DateTime Function()? clock,
    Random? random,
  })  : _preferences = preferences,
        _secureStore = secureStore,
        _clock = clock ?? DateTime.now,
        _random = random ?? Random.secure();

  static const String _clientsKey = 'lan_api_clients_v2';

  final SharedPreferences _preferences;
  final SecureStringStore _secureStore;
  final DateTime Function() _clock;
  final Random _random;

  Future<List<ApiPairedClient>> listClients() async {
    return _loadClients();
  }

  Future<ApiPairedClient> addClient({
    required String secret,
    String? label,
  }) async {
    return upsertClient(
      id: _newId(),
      secret: secret,
      label: label,
    );
  }

  /// Stores or replaces a client by server-assigned [id] (central server pairing).
  Future<ApiPairedClient> upsertClient({
    required String id,
    required String secret,
    String? label,
  }) async {
    final normalizedId = id.trim();
    if (normalizedId.isEmpty) {
      throw ArgumentError('Client-ID darf nicht leer sein.');
    }
    final normalizedSecret = secret.trim();
    if (normalizedSecret.isEmpty) {
      throw ArgumentError('Secret darf nicht leer sein.');
    }
    final safeLabel = (label ?? '').trim();

    final phc = await hashSecretToArgon2idPhc(normalizedSecret, _random);
    final nowIso = _clock().toUtc().toIso8601String();

    final clients = await _loadClients();
    final existingIndex = clients.indexWhere((c) => c.id == normalizedId);
    final client = ApiPairedClient(
      id: normalizedId,
      label: safeLabel,
      secretHashPhc: phc,
      createdAtUtcIso: existingIndex >= 0 ? clients[existingIndex].createdAtUtcIso : nowIso,
    );

    if (existingIndex >= 0) {
      clients[existingIndex] = client;
    } else {
      clients.add(client);
    }
    await _saveClients(clients);
    return client;
  }

  Future<void> revokeClient(String clientId) async {
    final id = clientId.trim();
    if (id.isEmpty) return;
    final clients = await _loadClients();
    final nowIso = _clock().toUtc().toIso8601String();
    final updated = clients
        .map((c) => c.id == id && !c.isRevoked ? ApiPairedClient(
              id: c.id,
              label: c.label,
              secretHashPhc: c.secretHashPhc,
              createdAtUtcIso: c.createdAtUtcIso,
              revokedAtUtcIso: nowIso,
            ) : c)
        .toList(growable: false);
    await _saveClients(updated);
  }

  /// Entfernt den Client vollständig aus der Konfiguration (nicht nur Sperre).
  Future<void> deleteClient(String clientId) async {
    final id = clientId.trim();
    if (id.isEmpty) return;
    final clients = await _loadClients();
    final updated = clients.where((c) => c.id != id).toList(growable: false);
    await _saveClients(updated);
  }

  Future<bool> isAuthorizedBearer(String bearerSecret) async {
    final token = bearerSecret.trim();
    if (token.isEmpty) return false;

    final clients = await _loadClients();
    for (final client in clients) {
      if (client.isRevoked) continue;
      try {
        if (await verifySecretAgainstArgon2idPhc(token, client.secretHashPhc)) {
          return true;
        }
      } on FormatException {
        continue;
      }
    }
    return false;
  }

  Future<List<ApiPairedClient>> _loadClients() async {
    final raw = await readStringWithLegacyMigration(
      secure: _secureStore,
      prefs: _preferences,
      key: _clientsKey,
    );
    if (raw == null || raw.trim().isEmpty) return <ApiPairedClient>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <ApiPairedClient>[];
      return decoded
          .whereType<Map>()
          .map((e) => e.map((k, v) => MapEntry(k.toString(), v)) as Map<String, Object?>)
          .map(ApiPairedClient.fromJson)
          .toList(growable: true);
    } catch (_) {
      return <ApiPairedClient>[];
    }
  }

  Future<void> _saveClients(List<ApiPairedClient> clients) async {
    final list = clients.map((c) => c.toJson()).toList(growable: false);
    await _secureStore.write(_clientsKey, jsonEncode(list));
    await _preferences.remove(_clientsKey);
  }

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }

  String _newId() {
    final bytes = _randomBytes(16);
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }
}
