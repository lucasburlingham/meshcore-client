import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../connector/meshcore_connector.dart';
import '../../models/contact.dart';
import '../../services/pq_service.dart';

/// Embeddable view (no Scaffold) for the Encryption settings pane.
///
/// Manages the app's ML-KEM-768 key pair and the public key stored for each
/// contact. Messages to a contact with a key are encrypted in transit.
class EncryptionView extends StatelessWidget {
  const EncryptionView({super.key});

  @override
  Widget build(BuildContext context) {
    final pq = context.watch<PqService>();
    final contacts = context.watch<MeshCoreConnector>().contacts;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Messages to a contact with a public key are encrypted with a '
          'post-quantum algorithm (ML-KEM-768 + AES-256-GCM) and decrypted '
          'in place on arrival. Share your public key with your contacts and '
          'paste theirs below.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        _OwnKeyCard(pq: pq),
        const SizedBox(height: 16),
        Text('Contact keys', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (contacts.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No contacts yet.'),
          ),
        for (final c in contacts)
          ListTile(
            leading: Icon(
              pq.hasPeerKey(c.publicKeyHex) ? Icons.lock : Icons.lock_open,
              color: pq.hasPeerKey(c.publicKeyHex) ? Colors.green : null,
            ),
            title: Text(c.name),
            subtitle: Text(
              pq.hasPeerKey(c.publicKeyHex)
                  ? 'Key ${pq.peerFingerprint(c.publicKeyHex)}'
                  : 'No key, messages sent in plaintext',
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editContactKey(context, c),
          ),
      ],
    );
  }

  Future<void> _editContactKey(BuildContext context, Contact contact) {
    return showDialog<void>(
      context: context,
      builder: (_) => _KeyDialog(
        title: 'Key for ${contact.name}',
        hint: 'mlkem768-pub AAAA...',
        initial: context.read<PqService>().peerKeyText(contact.publicKeyHex),
        helper:
            'Paste ${contact.name}\'s public key or load it from a file. '
            'Leave empty and save to remove it.',
        onSave: (text) async {
          final pq = context.read<PqService>();
          if (text.trim().isEmpty) {
            await pq.clearPeerKey(contact.publicKeyHex);
            return true;
          }
          return pq.setPeerKey(contact.publicKeyHex, text);
        },
        extraActions: [
          if (context.read<PqService>().hasPeerKey(contact.publicKeyHex))
            TextButton(
              onPressed: () async {
                await context.read<PqService>().restartSession(
                  contact.publicKeyHex,
                );
                if (context.mounted) Navigator.of(context).pop();
              },
              child: const Text('Resend key'),
            ),
        ],
      ),
    );
  }
}

class _OwnKeyCard extends StatefulWidget {
  final PqService pq;
  const _OwnKeyCard({required this.pq});

  @override
  State<_OwnKeyCard> createState() => _OwnKeyCardState();
}

class _OwnKeyCardState extends State<_OwnKeyCard> {
  bool _showPrivate = false;

  Future<void> _copy(String label, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$label copied')));
  }

  Future<void> _generate() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Generate new key pair?'),
        content: const Text(
          'Your current key pair is replaced. Contacts must be given your new '
          'public key before they can send you encrypted messages again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Generate'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.pq.generateKeyPair();
      if (mounted) setState(() => _showPrivate = false);
    }
  }

  Future<void> _importPrivate() {
    return showDialog<void>(
      context: context,
      builder: (_) => _KeyDialog(
        title: 'Import private key',
        hint: 'mlkem768-seed AAAA...',
        helper:
            'Paste a private key or load it from a file. This replaces your '
            'current key pair.',
        onSave: widget.pq.importPrivateKey,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pq = widget.pq;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('My key pair', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Fingerprint ${pq.ownFingerprint}'),
            const SizedBox(height: 8),
            const Text('Public key (share this)'),
            SelectableText(
              pq.ownPublicKeyText,
              maxLines: 3,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy public key'),
                  onPressed: () => _copy('Public key', pq.ownPublicKeyText),
                ),
                TextButton.icon(
                  icon: Icon(
                    _showPrivate ? Icons.visibility_off : Icons.visibility,
                  ),
                  label: Text(
                    _showPrivate ? 'Hide private key' : 'Show private key',
                  ),
                  onPressed: () => setState(() => _showPrivate = !_showPrivate),
                ),
              ],
            ),
            if (_showPrivate) ...[
              SelectableText(
                pq.ownPrivateKeyText,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              ),
              TextButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('Copy private key'),
                onPressed: () => _copy('Private key', pq.ownPrivateKeyText),
              ),
            ],
            const Divider(),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.vpn_key_outlined),
                  label: const Text('Generate new key pair'),
                  onPressed: _generate,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Import / edit private key'),
                  onPressed: _importPrivate,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Paste-or-pick dialog for a key. [onSave] returns false for an invalid key.
class _KeyDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String helper;
  final String? initial;
  final Future<bool> Function(String text) onSave;
  final List<Widget> extraActions;

  const _KeyDialog({
    required this.title,
    required this.hint,
    required this.helper,
    required this.onSave,
    this.initial,
    this.extraActions = const [],
  });

  @override
  State<_KeyDialog> createState() => _KeyDialogState();
}

class _KeyDialogState extends State<_KeyDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final file = await openFile();
      if (file == null) return;
      final text = await file.readAsString();
      setState(() {
        _controller.text = text.trim();
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Could not read file: $e');
    }
  }

  Future<void> _save() async {
    final ok = await widget.onSave(_controller.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = 'Not a valid key');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.helper),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              minLines: 3,
              maxLines: 6,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              decoration: InputDecoration(
                hintText: widget.hint,
                border: const OutlineInputBorder(),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Load from file'),
                  onPressed: _pickFile,
                ),
                TextButton.icon(
                  icon: const Icon(Icons.paste),
                  label: const Text('Paste'),
                  onPressed: () async {
                    final data = await Clipboard.getData(Clipboard.kTextPlain);
                    if (data?.text != null) {
                      setState(() {
                        _controller.text = data!.text!.trim();
                        _error = null;
                      });
                    }
                  },
                ),
                ...widget.extraActions,
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
