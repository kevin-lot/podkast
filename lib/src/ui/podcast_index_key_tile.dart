/// The Podcast Index key in the settings: see [PodcastIndexKeyTile].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../library/podcast_index_key.dart';
import '../providers/services.dart';

/// Whether a Podcast Index key is set; a tap opens the form to enter,
/// change or remove it. The key is the user's own: it is not in the app.
class PodcastIndexKeyTile extends ConsumerWidget {
  const PodcastIndexKeyTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(podcastIndexKeyProvider);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListTile(
        leading: const Icon(Icons.key),
        title: const Text('Podcast Index key'),
        subtitle: Text(
          store.credentials == null
              ? 'Not set: search uses Apple only, no Trending'
              : 'Set: search uses Podcast Index and Apple',
        ),
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => PodcastIndexKeyDialog(store: store),
        ),
      ),
    );
  }
}

/// The form: the key and the secret (hidden), saved encrypted on the
/// device.
class PodcastIndexKeyDialog extends StatefulWidget {
  const PodcastIndexKeyDialog({super.key, required this.store});

  final PodcastIndexKeyStore store;

  @override
  State<PodcastIndexKeyDialog> createState() => _PodcastIndexKeyDialogState();
}

class _PodcastIndexKeyDialogState extends State<PodcastIndexKeyDialog> {
  late final _key = TextEditingController(
    text: widget.store.credentials?.apiKey,
  );
  late final _secret = TextEditingController(
    text: widget.store.credentials?.apiSecret,
  );
  var _secretShown = false;

  @override
  void dispose() {
    _key.dispose();
    _secret.dispose();
    super.dispose();
  }

  bool get _complete =>
      _key.text.trim().isNotEmpty && _secret.text.trim().isNotEmpty;

  Future<void> _save() async {
    await widget.store.save(apiKey: _key.text, apiSecret: _secret.text);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove() async {
    await widget.store.clear();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Podcast Index key'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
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
                tooltip: _secretShown ? 'Hide the secret' : 'Show the secret',
                icon: Icon(
                  _secretShown ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _secretShown = !_secretShown),
              ),
            ),
            enableSuggestions: false,
            obscureText: !_secretShown,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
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
  );
}
