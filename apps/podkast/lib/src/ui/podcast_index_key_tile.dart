/// The Podcast Index key in the settings: see [PodcastIndexKeyTile].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../library/podcast_index_key.dart';
import '../providers/services.dart';
import '../providers/state.dart';

/// The form: the key and the secret (hidden), saved encrypted on the
/// device.
class PodcastIndexKeyDialog extends StatefulWidget {
  const PodcastIndexKeyDialog({super.key, required this.store});

  final PodcastIndexKeyStore store;

  @override
  State<PodcastIndexKeyDialog> createState() => _PodcastIndexKeyDialogState();
}

/// Whether a Podcast Index key is set; a tap opens the form to enter,
/// change or remove it. The key is the user's own: it is not in the app.
class PodcastIndexKeyTile extends ConsumerWidget {
  const PodcastIndexKeyTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final set = ref.watch(podcastIndexCredentialsProvider) != null;
    return ListTile(
      leading: const Icon(Icons.key),
      onTap: () => showDialog<void>(
        builder: (_) =>
            PodcastIndexKeyDialog(store: ref.read(podcastIndexKeyProvider)),
        context: context,
      ),
      subtitle: Text(
        set
            ? 'Set: search uses Podcast Index and Apple'
            : 'Not set: search uses Apple only, no Trending',
      ),
      title: const Text('Podcast Index key'),
    );
  }
}

class _PodcastIndexKeyDialogState extends State<PodcastIndexKeyDialog> {
  late final _key = TextEditingController(
    text: widget.store.credentials?.apiKey,
  );

  late final _secret = TextEditingController(
    text: widget.store.credentials?.apiSecret,
  );

  var _secretShown = false;

  bool get _complete =>
      _key.text.trim().isNotEmpty && _secret.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) => AlertDialog(
    actions: [
      if (widget.store.credentials != null)
        TextButton(onPressed: _remove, child: const Text('Remove')),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _complete ? _save : null,
        child: const Text('Save'),
      ),
    ],
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: .stretch,
        mainAxisSize: .min,
        children: [
          const Text(
            'Get a free key and secret at api.podcastindex.org/signup. '
            'They stay on this device, encrypted.',
          ),
          const SizedBox(height: 16),
          TextField(
            autocorrect: false,
            controller: _key,
            decoration: const InputDecoration(labelText: 'API key'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          TextField(
            autocorrect: false,
            controller: _secret,
            decoration: InputDecoration(
              labelText: 'API secret',
              suffixIcon: IconButton(
                icon: Icon(
                  _secretShown ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _secretShown = !_secretShown),
                tooltip: _secretShown ? 'Hide the secret' : 'Show the secret',
              ),
            ),
            enableSuggestions: false,
            obscureText: !_secretShown,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    title: const Text('Podcast Index key'),
  );

  @override
  void dispose() {
    _key.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    await widget.store.clear();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    await widget.store.save(apiKey: _key.text, apiSecret: _secret.text);
    if (mounted) Navigator.of(context).pop();
  }
}
