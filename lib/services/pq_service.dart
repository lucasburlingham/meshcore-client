import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../storage/pq_key_store.dart';
import 'pq_crypto.dart';

class _OfferAssembly {
  final String id;
  final int count;
  final Map<int, String> parts = {};
  _OfferAssembly(this.id, this.count);
}

/// Per-contact post-quantum message encryption.
///
/// Each side owns an ML-KEM-768 key pair. To message a contact you store their
/// public key; the first send encapsulates a secret to it and transmits the
/// KEM ciphertext in-band (a short run of hidden `PQK1:` messages). After that
/// every message is AES-256-GCM encrypted under a key derived from that secret
/// and a per-message salt. Each direction has its own secret.
class PqService extends ChangeNotifier {
  final PqKeyStore _store;
  Uint8List? _seed;
  Uint8List? _publicKey;
  final Map<String, PqContactRecord> _contacts = {};
  final Map<String, _OfferAssembly> _assemblies = {};

  PqService(this._store);

  Future<void> load() async {
    _seed = await _store.loadIdentitySeed();
    if (_seed == null) {
      _seed = PqCrypto.generateSeed();
      await _store.saveIdentitySeed(_seed);
    }
    _publicKey = PqCrypto.publicKeyFromSeed(_seed!);
    for (final r in await _store.loadContacts()) {
      _contacts[r.contactKey] = r;
    }
  }

  // ---- Own key pair ----------------------------------------------------

  String get ownPublicKeyText => PqCrypto.encodePublicKey(_publicKey!);
  String get ownPrivateKeyText => PqCrypto.encodeSeed(_seed!);
  String get ownFingerprint => PqCrypto.fingerprint(_publicKey!);

  /// Replaces the key pair. Secrets peers derived from the old public key can
  /// no longer be recovered, so inbound sessions are dropped.
  Future<void> generateKeyPair() => _replaceSeed(PqCrypto.generateSeed());

  /// Installs a key pair from `mlkem768-seed <base64>` text. Returns false if
  /// the text is not a valid private key.
  Future<bool> importPrivateKey(String text) async {
    final seed = PqCrypto.parseSeed(text);
    if (seed == null) return false;
    await _replaceSeed(seed);
    return true;
  }

  Future<void> _replaceSeed(Uint8List seed) async {
    _seed = seed;
    _publicKey = PqCrypto.publicKeyFromSeed(seed);
    await _store.saveIdentitySeed(seed);
    for (final key in _contacts.keys.toList()) {
      await _save(_contacts[key]!.copyWith(inSecret: null));
    }
    _assemblies.clear();
    notifyListeners();
  }

  // ---- Contact keys ----------------------------------------------------

  bool hasPeerKey(String contactKey) =>
      _contacts[contactKey]?.peerPublic != null;

  bool hasInboundSession(String contactKey) =>
      _contacts[contactKey]?.inSecret != null;

  String? peerKeyText(String contactKey) {
    final key = _contacts[contactKey]?.peerPublic;
    return key == null ? null : PqCrypto.encodePublicKey(key);
  }

  String? peerFingerprint(String contactKey) {
    final key = _contacts[contactKey]?.peerPublic;
    return key == null ? null : PqCrypto.fingerprint(key);
  }

  /// Stores or replaces a contact's public key and restarts the outbound
  /// session. Returns false if [text] is not a valid ML-KEM-768 public key.
  Future<bool> setPeerKey(String contactKey, String text) async {
    final key = PqCrypto.parsePublicKey(text);
    if (key == null) return false;
    final existing =
        _contacts[contactKey] ?? PqContactRecord(contactKey: contactKey);
    await _save(
      existing.copyWith(
        peerPublic: key,
        outSecret: null,
        outCiphertext: null,
        offerSent: false,
      ),
    );
    notifyListeners();
    return true;
  }

  /// Forgets the outbound secret so the next message sends a fresh key offer
  /// (use if the contact reports they cannot read our messages).
  Future<void> restartSession(String contactKey) async {
    final existing = _contacts[contactKey];
    if (existing == null) return;
    await _save(
      existing.copyWith(outSecret: null, outCiphertext: null, offerSent: false),
    );
    notifyListeners();
  }

  Future<void> clearPeerKey(String contactKey) async {
    final existing = _contacts[contactKey];
    if (existing == null) return;
    await _save(
      existing.copyWith(
        peerPublic: null,
        outSecret: null,
        outCiphertext: null,
        offerSent: false,
      ),
    );
    notifyListeners();
  }

  Future<void> _save(PqContactRecord record) async {
    if (record.isEmpty) {
      _contacts.remove(record.contactKey);
      await _store.deleteContact(record.contactKey);
    } else {
      _contacts[record.contactKey] = record;
      await _store.saveContact(record);
    }
  }

  // ---- Sending ---------------------------------------------------------

  /// True when messages to this contact are encrypted.
  bool encryptsTo(String contactKey) => hasPeerKey(contactKey);

  /// Plaintext budget for a contact given the radio's text limit.
  int maxPlaintextBytes(String contactKey, int maxWireBytes) =>
      encryptsTo(contactKey)
      ? PqCrypto.maxPlaintextBytes(maxWireBytes)
      : maxWireBytes;

  /// Returns the wire text for [plaintext]. Synchronous so it can be used to
  /// predict ACK hashes. Messages that are already protocol traffic (offers,
  /// ciphertext) and contacts without a key pass through unchanged.
  String encryptFor(String contactKey, String plaintext) {
    final record = _contacts[contactKey];
    if (record?.peerPublic == null ||
        plaintext.startsWith(PqCrypto.messagePrefix) ||
        plaintext.startsWith(PqCrypto.offerPrefix)) {
      return plaintext;
    }
    var current = record!;
    if (current.outSecret == null) {
      final enc = PqCrypto.encapsulate(current.peerPublic!);
      current = current.copyWith(
        outSecret: enc.secret,
        outCiphertext: enc.ciphertext,
        offerSent: false,
      );
      _contacts[contactKey] = current;
      _store.saveContact(current);
    }
    return PqCrypto.encryptMessage(current.outSecret!, plaintext);
  }

  /// Offer chunks the contact still needs before it can read our messages.
  List<String> pendingOfferChunks(String contactKey) {
    final r = _contacts[contactKey];
    if (r == null || r.offerSent || r.outCiphertext == null) return const [];
    return PqCrypto.buildOfferChunks(r.outCiphertext!);
  }

  Future<void> markOfferSent(String contactKey) async {
    final r = _contacts[contactKey];
    if (r == null) return;
    await _save(r.copyWith(offerSent: true));
  }

  // ---- Receiving -------------------------------------------------------

  static bool isOffer(String text) => text.startsWith(PqCrypto.offerPrefix);
  static bool isEncrypted(String text) =>
      text.startsWith(PqCrypto.messagePrefix);

  /// Decrypts [text] from [contactKey], or null when it cannot be decrypted.
  String? decrypt(String contactKey, String text) {
    final secret = _contacts[contactKey]?.inSecret;
    if (secret == null) return null;
    return PqCrypto.decryptMessage(secret, text);
  }

  /// Feeds one offer chunk. Returns true when it completed an offer and a new
  /// inbound session was established.
  Future<bool> handleOfferChunk(String contactKey, String text) async {
    final chunk = PqCrypto.parseOfferChunk(text);
    if (chunk == null || _seed == null) return false;
    var asm = _assemblies[contactKey];
    if (asm == null || asm.id != chunk.id || asm.count != chunk.count) {
      asm = _OfferAssembly(chunk.id, chunk.count);
      _assemblies[contactKey] = asm;
    }
    asm.parts[chunk.index] = chunk.data;
    if (asm.parts.length < asm.count) return false;

    _assemblies.remove(contactKey);
    final body = StringBuffer();
    for (var i = 0; i < asm.count; i++) {
      body.write(asm.parts[i]);
    }
    try {
      final secret = PqCrypto.decapsulate(
        _seed!,
        PqCrypto.decodeOfferBody(body.toString()),
      );
      if (secret == null) return false;
      final existing =
          _contacts[contactKey] ?? PqContactRecord(contactKey: contactKey);
      await _save(existing.copyWith(inSecret: secret));
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }
}
