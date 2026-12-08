# Offband MeshCore

Open-source Flutter client for MeshCore LoRa mesh networking devices.

> **Offband MeshCore** is an independent fork of **[MeshCore Open](https://github.com/zjs81/meshcore-open)** by [zjs81](https://github.com/zjs81), used under the MIT License. Full credit to the original project — see [Credits](#credits).

## Overview

Offband MeshCore is a cross-platform mobile application for communicating with MeshCore LoRa mesh network devices via Bluetooth Low Energy (BLE). The app enables long-range, off-grid communication through peer-to-peer messaging, public channels, and mesh networking capabilities.

## Screenshots

<table>
  <tr>
    <td><img src="docs/screenshots/contacts.jpg" width="200"/><br/><p align="center"><b>Contacts</b></p></td>
    <td><img src="docs/screenshots/chat1.jpg" width="200"/><br/><p align="center"><b>Chat</b></p></td>
    <td><img src="docs/screenshots/chat2.jpg" width="200"/><br/><p align="center"><b>Reactions</b></p></td>
    <td><img src="docs/screenshots/map.jpg" width="200"/><br/><p align="center"><b>Map</b></p></td>
    <td><img src="docs/screenshots/channels.jpg" width="200"/><br/><p align="center"><b>Channels</b></p></td>
  </tr>
</table>

## Download & Install

> **Release candidate** — expect rough edges; please [report bugs](https://github.com/OffbandMesh/meshcore-client/issues). Grab the newest build from [**Releases**](https://github.com/OffbandMesh/meshcore-client/releases).

- **Windows (x64):** download `OffbandMeshcore-*-win-x64.zip`, extract it anywhere, and run `offband_meshcore.exe`. The build is unsigned, so Windows SmartScreen will warn — click **More info → Run anyway**.
- **Android:** download the `.apk` and install it (you may need to allow "install from unknown sources").
- **iOS / macOS / Linux:** build from source for now — see [Getting Started](#getting-started).

## Features

### Core Functionality

- **Direct Messaging**: Private encrypted conversations with individual contacts
- **Public Channels**: Broadcast messages to channel subscribers on the mesh network
- **Contact Management**: Organize contacts, track last seen times, and manage conversation history
- **Contact Groups**: Create custom groups to organize your mesh network contacts
- **Message Reactions**: React to messages with emoji responses
- **Message Replies**: Thread conversations with inline reply functionality
- **Post-Quantum Message Encryption**: Optional in-app, in-transit encryption per contact (see [below](#in-app-encryption))

### Mesh Network

- **Path Visualization**: View routing paths and signal quality for each contact
- **Route Management**: Manual path overriding and automatic route rotation
- **Signal Metrics**: Real-time SNR (Signal-to-Noise Ratio) tracking
- **Node Discovery**: Automatic detection of nearby mesh nodes
- **Repeater Support**: Connect to and manage repeater nodes for extended range

### Map & Location

- **Live Map View**: Real-time visualization of mesh network nodes on an interactive map
- **Node Filtering**: Filter by node type (chat, repeater, sensor) and time range
- **Location Sharing**: Share GPS coordinates and custom markers with contacts
- **Offline Maps**: Download map tiles for offline use in remote areas
- **MGRS Coordinates**: Support for Military Grid Reference System coordinate format

### Device Management

- **BLE, USB, TCP Connection**: Scan and connect to MeshCore devices via Bluetooth, USB or TCP
- **Device Settings**: Configure radio parameters, power settings, and network options
- **Battery Monitoring**: Real-time battery status with chemistry-specific voltage curves
- **Firmware Updates**: Over-the-air firmware updates via BLE (coming soon)

### Repeater Hub

- **CLI Access**: Full command-line interface to repeater nodes
- **Settings Management**: Configure repeater behavior, power limits, and network settings
- **Statistics Dashboard**: View repeater traffic, connected clients, and system health
- **Remote Management**: Administer repeaters from anywhere on the mesh network

## Technical Details

### Architecture

- **Framework**: Flutter 3.38.5 / Dart 3.10.4
- **State Management**: Provider pattern with ChangeNotifier
- **BLE Protocol**: Nordic UART Service (NUS) over Bluetooth Low Energy
- **Storage**: Local SQLite database for messages and contact data
- **Encryption**: End-to-end encryption for private messages using the MeshCore protocol, plus optional in-app post-quantum encryption (see [In-App Encryption](#in-app-encryption))

### In-App Encryption

Type plaintext, send ciphertext. Open **Settings → Encryption** to manage keys, SSH-style:

- **My key pair**: an ML-KEM-768 (FIPS 203) key pair is created on first launch. Copy your public key (`mlkem768-pub ...`) to share it; view/copy the private key (`mlkem768-seed ...`), import one by pasting it or loading a file, or generate a new pair.
- **Contact keys**: tap a contact to paste or load from file their public key, edit it, or remove it. Keys live in a local SQLite database (`pq_keys.sqlite`) next to the app's other data, keyed by contact.
- Once a contact has a key, messages to them are encrypted automatically and incoming messages from them are decrypted in place, showing plaintext in the chat. Contacts without a key behave as before. Encryption is in transit only: history is stored as plaintext.

How it works:

1. The first message to a contact encapsulates a secret to their ML-KEM-768 public key and sends the KEM ciphertext in-band as a short burst of hidden `PQK1:` messages (~12; one time per contact, never shown in chat). Each direction has its own secret.
2. Every message is `PQ1:` + base64 of `salt (8 B) || AES-256-GCM(ciphertext + 16 B tag)`. The key and nonce are derived with HKDF-SHA256 from the secret and the message salt.
3. The salt is derived from the secret and plaintext so retries produce identical text (MeshCore predicts delivery ACKs from the exact bytes).

Limitations: encryption overhead cuts the plaintext limit to ~90 bytes per message, both sides must have each other's public key, and if you regenerate your key pair, contacts must update your public key. Encryption UI strings are currently English-only. If a message cannot be decrypted it shows as "Encrypted message (no matching key)"; use **Resend key** on the contact if the other side lost the key offer. Public keys should be exchanged over a trusted channel; compare fingerprints.

### Platform Support

| Feature            | Android (API 21+) | iOS (12+) | Linux | Windows | macOS |                Web                |
|--------------------|:-----------------:|:---------:|:-----:|:-------:|:-----:|:---------------------------------:|
| BLE companion      | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| USB companion      | ✅                | 🚧        | ✅   | ✅      | ✅    | ✅                                |
| TCP companion      | ✅                | 🚧        | ✅   | ✅      | ✅    | ❌<br>(requires websocket bridge) |
| Core Functionality | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| Mesh Network       | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| Map & Location     | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| Device Management  | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |
| Repeater Hub       | ✅                | ✅        | ✅   | ✅      | ✅    | ✅                                |

### Dependencies

| Package | Purpose |
|---------|---------|
| flutter_blue_plus | Bluetooth Low Energy communication |
| provider | State management |
| sqflite | Local database storage |
| flutter_map | Interactive map display |
| latlong2 | Geographic coordinate handling |
| flutter_local_notifications | Background notification support |
| smaz | Message compression |
| pointycastle | Cryptographic operations (AES-GCM) |
| pqcrypto | Pure-Dart ML-KEM-768 (post-quantum key encapsulation) |
| intl | Internationalization and date formatting |

## Getting Started

### Prerequisites

- Flutter SDK 3.38.5 or later
- Android Studio / Xcode (for mobile development)
- A MeshCore-compatible LoRa device

### Installation

1. **Clone the repository**

   ```bash
   git clone https://github.com/OffbandMesh/meshcore-client.git
   cd meshcore-client
   ```

2. **Install dependencies**

   ```bash
   flutter pub get
   ```

3. **Generate database code**

   ```bash
   dart run build_runner build
   ```

4. **Run the app**

   ```bash
   flutter run
   ```

### Building for Release

**Android APK:**

```bash
flutter build apk --release
```

For smaller downloads, build one APK per CPU architecture:

```bash
flutter build apk --release --split-per-abi
```

The APKs are in `build/app/outputs/flutter-apk/`; distribute the matching
`arm64-v8a`, `armeabi-v7a`, or `x86_64` APK for each device. For Google Play,
build an Android App Bundle instead so Play can deliver device-specific APKs:

```bash
flutter build appbundle --release
```

To investigate Dart code size for one architecture:

```bash
flutter build apk --release --target-platform android-arm64 --analyze-size
```

A 128 MiB universal APK measured in December 2026 contained approximately
20 MiB of llama/ggml libraries and 13 MiB of QR scanner libraries across all
architectures. Removing or replacing these dependencies could reduce size, but
would affect on-device translation or QR scanning respectively. Sizes vary
between builds, and savings overlap with ABI splitting.

**iOS:**

```bash
flutter build ios --release
```

## Project Structure

```
lib/
├── main.dart                    # App entry point
├── connector/
│   ├── meshcore_connector.dart  # BLE communication & state management
│   ├── meshcore_protocol.dart   # Protocol definitions & frame parsing
│   └── meshcore_uuids.dart      # Device names and IDs (add prefixes here!)
├── screens/
│   ├── scanner_screen.dart      # Device scanning (home screen)
│   ├── contacts_screen.dart     # Contact list
│   ├── chat_screen.dart         # Direct messaging
│   ├── channels_screen.dart     # Public channels
│   ├── map_screen.dart          # Network visualization map
│   ├── settings_screen.dart     # Device settings
│   └── repeater_hub_screen.dart # Repeater management
├── models/
│   ├── contact.dart             # Contact data model
│   ├── message.dart             # Message data structure
│   └── channel.dart             # Channel definitions
├── services/
│   ├── notification_service.dart      # Push notifications
│   ├── message_retry_service.dart     # Automatic message retry
│   ├── background_service.dart        # Background BLE connection
│   └── map_tile_cache_service.dart    # Offline map storage
└── storage/
    ├── message_store.dart       # Message persistence
    ├── contact_store.dart       # Contact database
    └── unread_store.dart        # Unread message tracking
```

## BLE Protocol

### Nordic UART Service (NUS)

- **Service UUID**: `6e400001-b5a3-f393-e0a9-e50e24dcca9e`
- **RX Characteristic**: `6e400002-b5a3-f393-e0a9-e50e24dcca9e` (Write to device)
- **TX Characteristic**: `6e400003-b5a3-f393-e0a9-e50e24dcca9e` (Notify from device)

### Device Discovery

Devices are discovered by scanning for BLE advertisements with known MeshCore device name prefixes. These are currently:
    - `MeshCore-`
    - `Whisper-`
    - `WisCore-`
    - `HT-`
    - `LowMesh_MC_`
    - `NRF52`

New device prefixes can be added in `lib/connector/meshcore_uuids.dart`.


### Message Format

Messages are transmitted as binary frames using a custom protocol optimized for LoRa transmission. See `meshcore_protocol.dart` for frame structure definitions.

## Configuration

### App Settings

- **Theme**: System default, light, or dark mode
- **Language**: Use one of 15 languages (English, Chinese, French, Spanish, Portuguese, German, Dutch, Polish, Swedish, Italian, Slovak, Slovene, Bulgarian, Russian, Ukrainian)
- **Notifications**: Configurable for messages, channels, and node advertisements
- **Battery Chemistry**: Support for NMC, LiFePO4, and LiPo battery types
- **Message Retry**: Automatic retry with configurable path clearing

### Device Settings

- **Radio Power**: Transmit power adjustment (10-30 dBm)
- **Frequency**: LoRa frequency configuration
- **Bandwidth**: Channel bandwidth selection
- **Spreading Factor**: Range vs. speed trade-off
- **Network ID**: Mesh network identifier

## Contributing

This is an open-source project. Contributions are welcome!

### Development Guidelines

- Follow the Flutter style guide
- Use Material 3 design components
- Write clear commit messages
- Test on both Android and iOS before submitting PRs

### Testing Post-Quantum Encryption

After installing dependencies and generating database code, run the focused checks and regression suite:

```bash
flutter analyze
flutter test test/services/pq_crypto_test.dart test/services/pq_service_test.dart
flutter test test/app/stale_keyboard_inset_app_test.dart
flutter test
```

For manual Android testing, run `flutter run -d <android-device-id>` on two phones. Pair each phone with its own MeshCore radio, ensure the radios can reach each other, and add each phone as a contact on the other.

**Key management (Settings → Encryption)**

1. Verify that a fingerprint and public key (`mlkem768-pub ...`) are shown. Copy and paste the public key to check it.
2. Show and copy the private key (`mlkem768-seed ...`), then hide it.
3. Generate a new key pair and confirm that the fingerprint changes. Import the old private key and confirm that the original fingerprint returns.
4. Try importing invalid text such as `hello`; verify that "Not a valid key" appears. Also test loading a key from a file.

**Per-contact keys and messaging**

1. On phone A, open **Settings → Encryption**, select B's contact, and save B's public key. Verify the lock icon and fingerprint appear. Repeat on B with A's public key.
2. Send a message from A to B and reply from B. Both chats should show plaintext, not `PQ1:...`, and neither should show `PQK1:` messages.
3. Verify that a message over the approximately 90-byte plaintext limit shows a warning. Confirm that delivery acknowledgements and retries still work.

**Failure and recovery**

- **Wrong key:** save a different valid key for B on A and send a message. B should show "Encrypted message (no matching key)".
- **Recovery:** correct B's key on A and tap **Resend key** on B's contact. B should decrypt new messages and earlier messages in place once the key offer arrives.
- **No key:** remove B's key on A and send a message. It should be sent and displayed as plaintext.
- **Regenerate:** generate a new key pair on B. A's messages to B should remain unreadable until A receives B's new public key.
- **Restart:** close and reopen the app; keys and contact settings should persist and encrypted chats should still work.

If raw frame capture is available, use the BLE debug log to check that outbound encrypted texts start with `PQ1:` or `PQK1:` and do not contain plaintext.

### Code Style

- Prefer `StatelessWidget` with `Consumer` for reactive UI
- Use `const` constructors where possible
- Keep functions small and focused
- Avoid premature abstractions
- Run dart format on all changes before submitting

## Support

For issues, questions, or feature requests, please open an issue on GitHub:
<https://github.com/OffbandMesh/meshcore-client/issues>

## Credits

Offband MeshCore is an independent fork of **[MeshCore Open](https://github.com/zjs81/meshcore-open)** by **zjs81**, used under the MIT License. The original copyright and license are retained in [LICENSE](LICENSE). Deep thanks to zjs81 and the upstream contributors.

- Built with [Flutter](https://flutter.dev/)
- Map tiles from [OpenStreetMap](https://www.openstreetmap.org/)
