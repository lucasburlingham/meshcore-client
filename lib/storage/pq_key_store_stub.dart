import 'dart:typed_data';

import 'pq_key_store.dart';

Future<PqKeyStore> openPqKeyStore() async => MemoryPqKeyStore();

/// Non-persistent store, used on platforms without native SQLite and in tests.
class MemoryPqKeyStore implements PqKeyStore {
  Uint8List? _seed;
  final Map<String, PqContactRecord> _contacts = {};

  @override
  Future<Uint8List?> loadIdentitySeed() async => _seed;

  @override
  Future<void> saveIdentitySeed(Uint8List? seed) async => _seed = seed;

  @override
  Future<List<PqContactRecord>> loadContacts() async =>
      _contacts.values.toList();

  @override
  Future<void> saveContact(PqContactRecord record) async =>
      _contacts[record.contactKey] = record;

  @override
  Future<void> deleteContact(String contactKey) async =>
      _contacts.remove(contactKey);

  @override
  Future<void> close() async {}
}
