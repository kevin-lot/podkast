/// The settings, opened from the logo: downloads, the Podcast Index key,
/// the subscriptions as OPML, and the podcasts folder.
library;

import 'dart:io' show FileSystemException;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app_version.dart';
import '../library/subscriptions_transfer.dart';
import '../providers/services.dart';
import '../providers/state.dart';
import 'downloads_screen.dart';
import 'formatting.dart';
import 'library_screen.dart';
import 'podcast_index_key_tile.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:all, :bytesOnDisk) = ref.watch(downloadListProvider);
    final done = all.where((d) => d.isDone).toList();
    final folder = ref.watch(localFolderProvider).folder;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const _Section('Online'),
          ListTile(
            leading: const Icon(Icons.download_for_offline_outlined),
            onTap: () => Navigator.of(context).push(DownloadsScreen.route()),
            subtitle: Text(
              done.isEmpty
                  ? 'Nothing downloaded'
                  : '${done.length} episode${done.length == 1 ? '' : 's'}'
                        ' · ${formatBytes(bytesOnDisk)} on this device',
            ),
            title: const Text('Downloads'),
          ),
          const PodcastIndexKeyTile(),
          const _Section('Subscriptions'),
          ListTile(
            leading: const Icon(Icons.upload_file),
            onTap: () => _export(context, ref),
            subtitle: const Text('An OPML file in Download, for any app'),
            title: const Text('Export subscriptions'),
          ),
          ListTile(
            leading: const Icon(Icons.file_open_outlined),
            onTap: () => _import(context, ref),
            subtitle: const Text('From an OPML file of any podcast app'),
            title: const Text('Import subscriptions'),
          ),
          const _Section('On this device'),
          ListTile(
            leading: const Icon(Icons.folder_open),
            onTap: () => chooseFolder(context, ref),
            subtitle: Text(folder ?? 'None'),
            title: const Text('Podcasts folder'),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Podkast $appVersion',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SettingsScreen());
}

Future<void> _export(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final subscriptions = ref.read(subscriptionsProvider);
  final count = subscriptions.podcasts.length;
  if (count == 0) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No subscriptions to export.')),
    );
    return;
  }
  try {
    final folder = await ref.read(exportFolderProvider)();
    final file = await exportSubscriptions(subscriptions, folder);
    final name = file.uri.pathSegments.last;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${_podcasts(count)} exported to ${folderName(folder)}/$name.',
        ),
      ),
    );
  } on FileSystemException catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text('Export failed: ${e.osError?.message ?? e.message}'),
      ),
    );
  }
}

Future<void> _import(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final String? opml;
  try {
    opml = await ref.read(textFilePickerProvider)();
  } on Exception catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Can’t read it: $e')));
    return;
  }
  if (opml == null) return;
  try {
    final (:added, :already) = await importSubscriptions(
      opml,
      ref.read(subscriptionsProvider),
      ref.read(feedsProvider),
    );
    final text = switch ((added, already)) {
      (0, 0) => 'No podcasts in this file.',
      (0, _) => 'Already subscribed to all ${_podcasts(already)}.',
      (_, 0) => '${_podcasts(added)} added.',
      _ => '${_podcasts(added)} added, $already already subscribed.',
    };
    messenger.showSnackBar(SnackBar(content: Text(text)));
  } on FormatException {
    messenger.showSnackBar(const SnackBar(content: Text('Not an OPML file.')));
  }
}

String _podcasts(int n) => n == 1 ? '1 podcast' : '$n podcasts';

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}
