/// The settings: the keys of Météo-France, and the sources of the data.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../keys.dart';
import '../providers.dart';

/// The title of the form and of the tile of [key].
String keyTitle(MeteoFranceKey key) => switch (key) {
  MeteoFranceKey.portal => 'Météo-France API key',
};

/// What [key] is, and where to get it.
String _keyHelp(MeteoFranceKey key) => switch (key) {
  MeteoFranceKey.portal =>
    'Get a free key at portail-api.meteofrance.fr, with the AROME-PI API. '
        'It stays on this device.',
};

/// The form of one key: hidden, saved on the device.
class KeyDialog extends StatefulWidget {
  const KeyDialog({super.key, required this.keyName, required this.keys});

  final MeteoFranceKey keyName;

  final MeteoFranceKeys keys;

  @override
  State<KeyDialog> createState() => _KeyDialogState();
}

/// The keys of Météo-France. The logo of the rain screen opens it.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SettingsScreen());

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final portal = ref.watch(portalKeyProvider).isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          _KeyTile(
            keyName: MeteoFranceKey.portal,
            subtitle: portal ? 'Set: the rain map' : 'Not set: no rain map',
          ),
          // The Licence Ouverte of the two asks for the source.
          const ListTile(
            leading: Icon(Icons.info_outline),
            subtitle: Text(
              'Rain: Météo-France, meteofrance.fr\n'
              'Map: Plan IGN, cartes.gouv.fr',
            ),
            title: Text('Sources'),
          ),
        ],
      ),
    );
  }
}

class _KeyDialogState extends State<KeyDialog> {
  late final _value = TextEditingController(text: widget.keys[widget.keyName]);

  var _shown = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    actions: [
      if (widget.keys[widget.keyName] != null)
        TextButton(onPressed: _remove, child: const Text('Remove')),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _value.text.trim().isEmpty ? null : _save,
        child: const Text('Save'),
      ),
    ],
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: .stretch,
        mainAxisSize: .min,
        children: [
          Text(_keyHelp(widget.keyName)),
          const SizedBox(height: 16),
          TextField(
            autocorrect: false,
            controller: _value,
            decoration: InputDecoration(
              labelText: 'Key',
              suffixIcon: IconButton(
                icon: Icon(_shown ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _shown = !_shown),
                tooltip: _shown ? 'Hide the key' : 'Show the key',
              ),
            ),
            enableSuggestions: false,
            // An HTTP header refuses the others, and its error shows the key.
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[!-~]')),
            ],
            obscureText: !_shown,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    title: Text(keyTitle(widget.keyName)),
  );

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    await widget.keys.remove(widget.keyName);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    await widget.keys.save(widget.keyName, _value.text);
    if (mounted) Navigator.of(context).pop();
  }
}

class _KeyTile extends ConsumerWidget {
  const _KeyTile({required this.keyName, required this.subtitle});

  final MeteoFranceKey keyName;

  final String subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
    leading: const Icon(Icons.key),
    onTap: () => unawaited(
      showDialog<void>(
        builder: (_) =>
            KeyDialog(keyName: keyName, keys: ref.read(keysProvider)),
        context: context,
      ),
    ),
    subtitle: Text(subtitle),
    title: Text(keyTitle(keyName)),
  );
}
