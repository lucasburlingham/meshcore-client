import 'package:flutter_test/flutter_test.dart';
import 'package:meshcore_open/services/pq_service.dart';
import 'package:meshcore_open/storage/pq_key_store_stub.dart';

void main() {
  test('key offer lets the contact decrypt in-place', () async {
    final alice = PqService(MemoryPqKeyStore());
    final bob = PqService(MemoryPqKeyStore());
    await alice.load();
    await bob.load();

    expect(alice.encryptFor('bob', 'hi'), 'hi'); // no key stored yet
    expect(await alice.setPeerKey('bob', 'junk'), isFalse);
    expect(await alice.setPeerKey('bob', bob.ownPublicKeyText), isTrue);

    final wire = alice.encryptFor('bob', 'secret text');
    expect(PqService.isEncrypted(wire), isTrue);
    expect(bob.decrypt('alice', wire), isNull); // offer not received yet

    for (final chunk in alice.pendingOfferChunks('bob').reversed) {
      await bob.handleOfferChunk('alice', chunk);
    }
    expect(bob.decrypt('alice', wire), 'secret text');

    await alice.markOfferSent('bob');
    expect(alice.pendingOfferChunks('bob'), isEmpty);
  });

  test('regenerating the key pair drops inbound sessions', () async {
    final alice = PqService(MemoryPqKeyStore());
    final bob = PqService(MemoryPqKeyStore());
    await alice.load();
    await bob.load();
    await alice.setPeerKey('bob', bob.ownPublicKeyText);
    alice.encryptFor('bob', 'x');
    for (final c in alice.pendingOfferChunks('bob')) {
      await bob.handleOfferChunk('alice', c);
    }
    expect(bob.hasInboundSession('alice'), isTrue);
    await bob.generateKeyPair();
    expect(bob.hasInboundSession('alice'), isFalse);
  });
}
