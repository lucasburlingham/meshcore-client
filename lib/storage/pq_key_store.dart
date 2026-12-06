import 'dart:typed_data';

import 'pq_key_store_stub.dart'
    if (dart.library.io) 'pq_key_store_io.dart'
    as impl;

/// Per-contact encryption state persisted in SQLite.
class PqContactRecord {
  final String contactKey;

  /// The contact's ML-KEM-768 public key (what we encrypt to).
  final Uint8List? peerPublic;

  /// Secret we encapsulated to [peerPublic]; encrypts what we send.
  final Uint8List? outSecret;

  /// KEM ciphertext the contact needs to derive [outSecret].
  final Uint8List? outCiphertext;
  final bool offerSent;

  /// Secret the contact encapsulated to our key; decrypts what we receive.
  final Uint8List? inSecret;

  const PqContactRecord({
    required this.contactKey,
    this.peerPublic,
    this.outSecret,
    this.outCiphertext,
    this.offerSent = false,
    this.inSecret,
  });

  PqContactRecord copyWith({
    Object? peerPublic = _unset,
    Object? outSecret = _unset,
    Object? outCiphertext = _unset,
    bool? offerSent,
    Object? inSecret = _unset,
  }) {
    return PqContactRecord(
      contactKey: contactKey,
      peerPublic: peerPublic == _unset
          ? this.peerPublic
          : peerPublic as Uint8List?,
      outSecret: outSecret == _unset ? this.outSecret : outSecret as Uint8List?,
      outCiphertext: outCiphertext == _unset
          ? this.outCiphertext
          : outCiphertext as Uint8List?,
      offerSent: offerSent ?? this.offerSent,
      inSecret: inSecret == _unset ? this.inSecret : inSecret as Uint8List?,
    );
  }

  bool get isEmpty =>
      peerPublic == null && outSecret == null && inSecret == null;

  static const Object _unset = Object();
}

abstract class PqKeyStore {
  /// Opens the SQLite-backed store (in-memory where SQLite is unavailable).
  static Future<PqKeyStore> open() => impl.openPqKeyStore();

  Future<Uint8List?> loadIdentitySeed();
  Future<void> saveIdentitySeed(Uint8List? seed);
  Future<List<PqContactRecord>> loadContacts();
  Future<void> saveContact(PqContactRecord record);
  Future<void> deleteContact(String contactKey);
  Future<void> close();
}
