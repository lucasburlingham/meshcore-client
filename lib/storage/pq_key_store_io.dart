import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'pq_key_store.dart';

Future<PqKeyStore> openPqKeyStore() async {
  final dir = await getApplicationSupportDirectory();
  if (!dir.existsSync()) dir.createSync(recursive: true);
  return SqlitePqKeyStore(sqlite3.open(p.join(dir.path, 'pq_keys.sqlite')));
}

class SqlitePqKeyStore implements PqKeyStore {
  final Database _db;

  SqlitePqKeyStore(this._db) {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS pq_identity (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        seed BLOB NOT NULL
      )''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS pq_contact_keys (
        contact_key TEXT PRIMARY KEY,
        peer_public BLOB,
        out_secret BLOB,
        out_ciphertext BLOB,
        offer_sent INTEGER NOT NULL DEFAULT 0,
        in_secret BLOB
      )''');
  }

  @override
  Future<Uint8List?> loadIdentitySeed() async {
    final rows = _db.select('SELECT seed FROM pq_identity WHERE id = 1');
    return rows.isEmpty ? null : rows.first['seed'] as Uint8List;
  }

  @override
  Future<void> saveIdentitySeed(Uint8List? seed) async {
    if (seed == null) {
      _db.execute('DELETE FROM pq_identity');
    } else {
      _db.execute(
        'INSERT OR REPLACE INTO pq_identity (id, seed) VALUES (1, ?)',
        [seed],
      );
    }
  }

  @override
  Future<List<PqContactRecord>> loadContacts() async {
    return [
      for (final r in _db.select('SELECT * FROM pq_contact_keys'))
        PqContactRecord(
          contactKey: r['contact_key'] as String,
          peerPublic: r['peer_public'] as Uint8List?,
          outSecret: r['out_secret'] as Uint8List?,
          outCiphertext: r['out_ciphertext'] as Uint8List?,
          offerSent: (r['offer_sent'] as int) != 0,
          inSecret: r['in_secret'] as Uint8List?,
        ),
    ];
  }

  @override
  Future<void> saveContact(PqContactRecord r) async {
    _db.execute(
      'INSERT OR REPLACE INTO pq_contact_keys '
      '(contact_key, peer_public, out_secret, out_ciphertext, offer_sent, '
      'in_secret) VALUES (?, ?, ?, ?, ?, ?)',
      [
        r.contactKey,
        r.peerPublic,
        r.outSecret,
        r.outCiphertext,
        r.offerSent ? 1 : 0,
        r.inSecret,
      ],
    );
  }

  @override
  Future<void> deleteContact(String contactKey) async {
    _db.execute('DELETE FROM pq_contact_keys WHERE contact_key = ?', [
      contactKey,
    ]);
  }

  @override
  Future<void> close() async => _db.close();
}
