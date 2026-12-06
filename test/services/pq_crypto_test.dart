import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshcore_open/services/pq_crypto.dart';

void main() {
  test('key text round-trips and rejects garbage', () {
    final seed = PqCrypto.generateSeed();
    final pub = PqCrypto.publicKeyFromSeed(seed);
    expect(PqCrypto.parseSeed(PqCrypto.encodeSeed(seed)), seed);
    expect(PqCrypto.parsePublicKey(PqCrypto.encodePublicKey(pub)), pub);
    expect(PqCrypto.parsePublicKey('mlkem768-pub AAAA'), isNull);
    expect(PqCrypto.parseSeed('not a key'), isNull);
  });

  test('offer + message flow decrypts for the receiver only', () {
    final bob = PqCrypto.generateSeed();
    final enc = PqCrypto.encapsulate(PqCrypto.publicKeyFromSeed(bob));

    final chunks = PqCrypto.buildOfferChunks(enc.ciphertext);
    expect(chunks.every((c) => utf8.encode(c).length <= 156), isTrue);
    final parsed = chunks.reversed.map(PqCrypto.parseOfferChunk).toList()
      ..sort((a, b) => a!.index.compareTo(b!.index));
    final body = parsed.map((c) => c!.data).join();
    final secret = PqCrypto.decapsulate(bob, PqCrypto.decodeOfferBody(body));
    expect(secret, enc.secret);

    final wire = PqCrypto.encryptMessage(enc.secret, 'héllo mesh 🔒');
    expect(wire.startsWith(PqCrypto.messagePrefix), isTrue);
    expect(wire.contains('mesh'), isFalse);
    expect(PqCrypto.decryptMessage(secret!, wire), 'héllo mesh 🔒');

    final eve = PqCrypto.decapsulate(PqCrypto.generateSeed(), enc.ciphertext);
    expect(PqCrypto.decryptMessage(eve!, wire), isNull);
  });

  test('salt is stable per message, differs across messages, tamper fails', () {
    final secret = PqCrypto.randomBytes(32);
    final a = PqCrypto.encryptMessage(secret, 'one');
    expect(PqCrypto.encryptMessage(secret, 'one'), a);
    expect(PqCrypto.encryptMessage(secret, 'two'), isNot(a));
    final tampered = '${a.substring(0, a.length - 2)}AA';
    expect(PqCrypto.decryptMessage(secret, tampered), isNull);
  });

  test('maxPlaintextBytes keeps the encrypted text within the limit', () {
    final secret = PqCrypto.randomBytes(32);
    const limit = 156;
    final n = PqCrypto.maxPlaintextBytes(limit);
    expect(
      utf8.encode(PqCrypto.encryptMessage(secret, 'x' * n)).length,
      lessThanOrEqualTo(limit),
    );
  });
}
