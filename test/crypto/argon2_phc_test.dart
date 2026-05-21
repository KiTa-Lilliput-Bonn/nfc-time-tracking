import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/crypto/argon2_phc.dart';

void main() {
  test('hash and verify roundtrip', () async {
    final rnd = Random(42);
    final phc = await hashSecretToArgon2idPhc('my-secret-token', rnd);
    expect(phc, startsWith(r'$argon2id$'));
    expect(await verifySecretAgainstArgon2idPhc('my-secret-token', phc), isTrue);
    expect(await verifySecretAgainstArgon2idPhc('other', phc), isFalse);
  });

  test('parseArgon2idPhc rejects invalid string', () {
    expect(() => parseArgon2idPhc('nope'), throwsFormatException);
  });
}
