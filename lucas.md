# Testing post-quantum encryption (branch `feature/pq-encryption`)

The Flutter app code was not compiled where it was written, so start with the build checks.

## 1. Build checks

```bash
git clone https://github.com/lucasburlingham/meshcore-client.git
cd meshcore-client
git checkout feature/pq-encryption
flutter pub get
flutter analyze
flutter test test/services/pq_crypto_test.dart test/services/pq_service_test.dart
flutter test test/app/stale_keyboard_inset_app_test.dart
```

Expected: no analyzer errors in the new or edited files. These files are new or touched: `lib/services/pq_*.dart`, `lib/storage/pq_key_store*.dart`, `lib/screens/settings/encryption_view.dart`, `meshcore_connector.dart`, `chat_screen.dart`, `settings_screen.dart`, `main.dart`.

If compile errors show up, fix them before moving on. Then run the full `flutter test` to check for regressions.

## 2. Run on Android

```bash
flutter run -d <android-device-id>
```

You need two phones running this build. Each phone pairs with its own MeshCore radio, and the two radios must be able to reach each other. Each phone needs the other as a contact.

## 3. Key management (Settings → Encryption)

1. Open Settings → **Encryption**. A key pair already exists. Check that a fingerprint and a public key (`mlkem768-pub ...`) are shown.
2. Tap **Copy public key**. Paste it somewhere to confirm it copied.
3. Tap **Show private key**. Check that a `mlkem768-seed ...` key appears, then hide it.
4. Tap **Generate new key pair**. Confirm the dialog. The fingerprint should change.
5. Tap **Import / edit private key**, paste the old private key, and save. The fingerprint should go back to the original.
6. Paste invalid text (e.g. `hello`) into the import field and save. You should see "Not a valid key".
7. Save a key from a file with **Load from file**.

## 4. Per-contact keys and sending

Call the phones A and B.

1. On A, open Settings → Encryption and tap B's contact. Paste B's public key and save. A lock icon and a key fingerprint should appear.
2. On B, do the same with A's public key.
3. On A, open the chat with B and send `hello from A`.
4. On B, the message should arrive as `hello from A`, not as `PQ1:...`.
5. Reply from B and check A sees the plaintext.
6. Check that no `PQK1:` messages appear in either chat.
7. Check the plaintext limit is roughly 90 bytes. A longer message should show the "too long" warning.

## 5. Failure cases

- **Wrong key:** on A, save a different valid key for B (e.g. a freshly generated one). Send a message. B should show "Encrypted message (no matching key)".
- **Recovery:** fix the key on A and tap **Resend key** on B's contact. Send again. B should now decrypt it. B's earlier messages should decrypt in place once the offer arrives.
- **No key:** remove B's key on A and send. The message goes out as plaintext and B shows it normally.
- **Regenerate:** generate a new key pair on B. A's messages to B stay unreadable until A gets B's new public key.
- **Restart:** close and reopen the app. Keys and contact settings should persist, and encrypted chats should still work.

## 6. Check what goes over the air

If you have a way to capture raw frames (the app's BLE debug log works), confirm outbound texts start with `PQ1:` or `PQK1:` and never contain your plaintext.

## Known limitations

- Encrypted messages are capped at about 90 bytes of plaintext.
- Both sides need each other's public key.
- Delivery acknowledgements and retries should still work, since retries send identical text. Check that a message to B shows as delivered.
- New UI strings are hard-coded English.
