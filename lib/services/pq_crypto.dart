import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';
import 'package:pqcrypto/pqcrypto.dart' show KyberKem, PqcKem;

/// Primitives for in-app message encryption (ML-KEM-768 + HKDF-SHA256 +
/// AES-256-GCM).
///
/// ML-KEM-768 (FIPS 203) is the post-quantum part: each side encapsulates a
/// 32-byte secret to the other's public key. Messages are then protected with
/// AES-256-GCM, whose 256-bit key keeps ~128-bit strength against Grover.
class PqCrypto {
  PqCrypto._();

  static const String publicKeyPrefix = 'mlkem768-pub';
  static const String privateKeyPrefix = 'mlkem768-seed';

  static const int seedBytes = 64;
  static const int saltBytes = 8;
  static const int tagBytes = 16;

  /// Wire prefix of an encrypted message.
  static const String messagePrefix = 'PQ1:';

  /// Wire prefix of a key-offer chunk: `PQK1:<id>:<index>:<count>:<data>`.
  static const String offerPrefix = 'PQK1:';

  static const int offerChunkChars = 128;

  static final KyberKem _kem = PqcKem.kyber768;
  static final Random _rng = Random.secure();

  static Uint8List randomBytes(int n) =>
      Uint8List.fromList(List<int>.generate(n, (_) => _rng.nextInt(256)));

  // ---- Key pairs and text encoding -------------------------------------

  /// A key pair is fully described by its 64-byte seed.
  static Uint8List generateSeed() => randomBytes(seedBytes);

  static Uint8List publicKeyFromSeed(Uint8List seed) =>
      _kem.generateKeyPair(seed).$1;

  static Uint8List secretKeyFromSeed(Uint8List seed) =>
      _kem.generateKeyPair(seed).$2;

  static String encodePublicKey(Uint8List publicKey) =>
      '$publicKeyPrefix ${base64.encode(publicKey)}';

  static String encodeSeed(Uint8List seed) =>
      '$privateKeyPrefix ${base64.encode(seed)}';

  /// Parses `mlkem768-pub <base64>` (a bare base64 body is also accepted).
  /// Returns null if the text is not a valid ML-KEM-768 public key.
  static Uint8List? parsePublicKey(String text) {
    final bytes = _decodeBody(text, publicKeyPrefix);
    if (bytes == null) return null;
    try {
      // Throws if the key is the wrong size or malformed.
      _kem.encapsulate(bytes);
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Parses `mlkem768-seed <base64>`. Returns null if invalid.
  static Uint8List? parseSeed(String text) {
    final bytes = _decodeBody(text, privateKeyPrefix);
    if (bytes == null || bytes.length != seedBytes) return null;
    return bytes;
  }

  static Uint8List? _decodeBody(String text, String prefix) {
    var body = text.trim();
    if (body.startsWith(prefix)) body = body.substring(prefix.length);
    body = body.replaceAll(RegExp(r'\s+'), '');
    if (body.isEmpty) return null;
    try {
      return Uint8List.fromList(base64.decode(base64.normalize(body)));
    } catch (_) {
      return null;
    }
  }

  /// Short human-comparable fingerprint (SHA-256, first 8 bytes) of a key.
  static String fingerprint(Uint8List publicKey) {
    final digest = sha256.convert(publicKey).bytes.sublist(0, 8);
    final hex = digest.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return [for (var i = 0; i < hex.length; i += 4) hex.substring(i, i + 4)]
        .join(':');
  }

  // ---- KEM -------------------------------------------------------------

  static ({Uint8List ciphertext, Uint8List secret}) encapsulate(
    Uint8List peerPublicKey,
  ) {
    final (ct, ss) = _kem.encapsulate(peerPublicKey);
    return (ciphertext: ct, secret: ss);
  }

  /// Recovers the shared secret from [ciphertext]. ML-KEM uses implicit
  /// rejection, so a wrong key yields garbage rather than an error; the
  /// mismatch is caught later when AES-GCM authentication fails.
  static Uint8List? decapsulate(Uint8List seed, Uint8List ciphertext) {
    try {
      return _kem.decapsulate(secretKeyFromSeed(seed), ciphertext);
    } catch (_) {
      return null;
    }
  }

  // ---- Message encryption ----------------------------------------------

  /// Encrypts [plaintext] under [secret] and returns the wire text.
  ///
  /// The salt is derived from the secret and plaintext, so re-encrypting the
  /// same message yields identical text. MeshCore predicts the delivery ACK
  /// from the exact outbound text, and retries re-encrypt, so this must be
  /// stable. Distinct messages always get distinct salts.
  static String encryptMessage(Uint8List secret, String plaintext) {
    final data = Uint8List.fromList(utf8.encode(plaintext));
    final salt = Uint8List.fromList(
      Hmac(
        sha256,
        secret,
      ).convert([...utf8.encode('salt'), ...data]).bytes.sublist(0, saltBytes),
    );
    final km = _deriveKeyAndNonce(secret, salt);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        true,
        AEADParameters(
          KeyParameter(km.$1),
          tagBytes * 8,
          km.$2,
          Uint8List.fromList(utf8.encode('MCPQ1')),
        ),
      );
    final sealed = cipher.process(data);
    final packed = Uint8List(saltBytes + sealed.length)
      ..setAll(0, salt)
      ..setAll(saltBytes, sealed);
    return messagePrefix + _b64(packed);
  }

  /// Decrypts wire text produced by [encryptMessage]; null if it fails
  /// authentication or is malformed.
  static String? decryptMessage(Uint8List secret, String wire) {
    if (!wire.startsWith(messagePrefix)) return null;
    try {
      final packed = _unb64(wire.substring(messagePrefix.length).trim());
      if (packed.length < saltBytes + tagBytes) return null;
      final salt = packed.sublist(0, saltBytes);
      final km = _deriveKeyAndNonce(secret, salt);
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(
            KeyParameter(km.$1),
            tagBytes * 8,
            km.$2,
            Uint8List.fromList(utf8.encode('MCPQ1')),
          ),
        );
      final plain = cipher.process(packed.sublist(saltBytes));
      return utf8.decode(plain);
    } catch (_) {
      return null;
    }
  }

  /// Largest plaintext (UTF-8 bytes) whose encrypted form fits in [maxWire].
  static int maxPlaintextBytes(int maxWire) {
    final avail = maxWire - messagePrefix.length;
    if (avail <= 0) return 0;
    final raw = (avail * 3) ~/ 4 - saltBytes - tagBytes;
    return raw < 0 ? 0 : raw;
  }

  static (Uint8List, Uint8List) _deriveKeyAndNonce(
    Uint8List secret,
    Uint8List salt,
  ) {
    final prk = Hmac(sha256, salt).convert(secret).bytes;
    final okm = <int>[];
    var t = <int>[];
    final info = utf8.encode('meshcore-pq1 key+nonce');
    for (var i = 1; okm.length < 44; i++) {
      t = Hmac(sha256, prk).convert([...t, ...info, i]).bytes;
      okm.addAll(t);
    }
    return (
      Uint8List.fromList(okm.sublist(0, 32)),
      Uint8List.fromList(okm.sublist(32, 44)),
    );
  }

  // ---- Key-offer chunking ----------------------------------------------

  /// Splits a KEM ciphertext into radio-sized text chunks.
  static List<String> buildOfferChunks(Uint8List ciphertext) {
    final id = randomBytes(2)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final body = _b64(ciphertext);
    final count = (body.length + offerChunkChars - 1) ~/ offerChunkChars;
    return [
      for (var i = 0; i < count; i++)
        '$offerPrefix$id:$i:$count:'
            '${body.substring(i * offerChunkChars, min(body.length, (i + 1) * offerChunkChars))}',
    ];
  }

  /// Parses one chunk; null if [text] is not a well-formed offer chunk.
  static OfferChunk? parseOfferChunk(String text) {
    if (!text.startsWith(offerPrefix)) return null;
    final parts = text.substring(offerPrefix.length).trim().split(':');
    if (parts.length != 4) return null;
    final index = int.tryParse(parts[1]);
    final count = int.tryParse(parts[2]);
    if (index == null || count == null) return null;
    if (count < 1 || count > 64 || index < 0 || index >= count) return null;
    return OfferChunk(parts[0], index, count, parts[3]);
  }

  static Uint8List decodeOfferBody(String body) => _unb64(body);

  static String _b64(Uint8List bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static Uint8List _unb64(String s) =>
      Uint8List.fromList(base64Url.decode(base64Url.normalize(s)));
}

class OfferChunk {
  final String id;
  final int index;
  final int count;
  final String data;
  const OfferChunk(this.id, this.index, this.count, this.data);
}
