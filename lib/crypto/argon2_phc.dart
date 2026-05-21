import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Argon2id mit Parametern orientiert an OWASP Password Storage (mobil vertretbar).
/// Speicherplatz: [memory] × 1 KiB Blöcke ≈ 19 MiB bei 19456.
final Argon2id defaultArgon2id = Argon2id(
  parallelism: 1,
  memory: 19456,
  iterations: 2,
  hashLength: 32,
);

/// Erzeugt einen PHC-kompatiblen String (`$argon2id$v=19$m=…,t=…,p=…$salt$hash`).
Future<String> hashSecretToArgon2idPhc(String secret, Random random) async {
  final salt = Uint8List.fromList(
    List.generate(16, (_) => random.nextInt(256)),
  );
  return hashSecretToArgon2idPhcWithSalt(secret, salt, defaultArgon2id);
}

Future<String> hashSecretToArgon2idPhcWithSalt(
  String secret,
  Uint8List salt,
  Argon2id algorithm,
) async {
  final key = await algorithm.deriveKey(
    secretKey: SecretKey(utf8.encode(secret)),
    nonce: salt,
  );
  final hashBytes = await key.extractBytes();
  final saltB64 = _base64NoPadding(salt);
  final hashB64 = _base64NoPadding(hashBytes);
  return '\$argon2id\$v=19\$m=${algorithm.memory},t=${algorithm.iterations},'
      'p=${algorithm.parallelism}\$$saltB64\$$hashB64';
}

/// Verifiziert [secret] gegen einen gespeicherten PHC-String (konstanter Zeitvergleich der Digests).
Future<bool> verifySecretAgainstArgon2idPhc(String secret, String phc) async {
  final parsed = parseArgon2idPhc(phc);
  final algorithm = Argon2id(
    parallelism: parsed.parallelism,
    memory: parsed.memory,
    iterations: parsed.iterations,
    hashLength: parsed.hash.length,
  );
  final key = await algorithm.deriveKey(
    secretKey: SecretKey(utf8.encode(secret)),
    nonce: parsed.salt,
  );
  final derived = Uint8List.fromList(await key.extractBytes());
  return _constantTimeEquals(derived, parsed.hash);
}

class ParsedArgon2idPhc {
  ParsedArgon2idPhc({
    required this.memory,
    required this.iterations,
    required this.parallelism,
    required this.salt,
    required this.hash,
  });

  final int memory;
  final int iterations;
  final int parallelism;
  final Uint8List salt;
  final Uint8List hash;
}

ParsedArgon2idPhc parseArgon2idPhc(String phc) {
  final trimmed = phc.trim();
  if (!trimmed.startsWith(r'$argon2id$')) {
    throw FormatException('Ungültiger PHC-String (argon2id erwartet).');
  }
  final parts = trimmed.split('\$').where((s) => s.isNotEmpty).toList();
  if (parts.length != 5 || parts[0] != 'argon2id') {
    throw FormatException('Ungültiger PHC-String (Segmente).');
  }
  final versionPart = parts[1];
  if (!versionPart.startsWith('v=') || versionPart != 'v=19') {
    throw FormatException('Nicht unterstützte Argon2-Version.');
  }
  final params = _parseParams(parts[2]);
  final salt = _decodePhcBase64(parts[3]);
  final hash = _decodePhcBase64(parts[4]);
  return ParsedArgon2idPhc(
    memory: params.$1,
    iterations: params.$2,
    parallelism: params.$3,
    salt: salt,
    hash: hash,
  );
}

(int, int, int) _parseParams(String segment) {
  final parts = segment.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  String? mStr;
  String? tStr;
  String? pStr;
  for (final p in parts) {
    final eq = p.indexOf('=');
    if (eq <= 0) continue;
    final k = p.substring(0, eq).trim();
    final v = p.substring(eq + 1).trim();
    switch (k) {
      case 'm':
        mStr = v;
      case 't':
        tStr = v;
      case 'p':
        pStr = v;
    }
  }
  final m = int.tryParse(mStr ?? '');
  final t = int.tryParse(tStr ?? '');
  final p = int.tryParse(pStr ?? '');
  if (m == null || t == null || p == null || m < 8 || t < 1 || p < 1) {
    throw FormatException('Ungültige Argon2-Parameter.');
  }
  return (m, t, p);
}

String _base64NoPadding(List<int> bytes) {
  return base64Encode(bytes).replaceAll('=', '');
}

Uint8List _decodePhcBase64(String encoded) {
  var s = encoded.trim();
  final pad = (4 - (s.length % 4)) % 4;
  if (pad > 0) {
    s = '$s${'=' * pad}';
  }
  try {
    return Uint8List.fromList(base64.decode(s));
  } on FormatException {
    throw FormatException('Ungültiges Base64 im PHC-String.');
  }
}

bool _constantTimeEquals(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
