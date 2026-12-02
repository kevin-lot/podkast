/// The settings, opened from the logo: downloads, the subscriptions as
/// OPML, and the podcasts folder.
library;

import 'dart:io' show File, FileSystemException;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app_version.dart';
import '../library/subscriptions_transfer.dart';
import '../providers/services.dart';
import '../providers/state.dart';
import 'downloads_screen.dart';
import 'formatting.dart';
import 'library_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SettingsScreen());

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
            title: const Text('Downloads'),
            subtitle: Text(
              done.isEmpty
                  ? 'Nothing downloaded'
                  : '${done.length} episode${done.length == 1 ? '' : 's'}'
                        ' · ${formatBytes(bytesOnDisk)} on this device',
            ),
            onTap: () => Navigator.of(context).push(DownloadsScreen.route()),
          ),
          const _Section('Subscriptions'),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Export subscriptions'),
            subtitle: const Text('An OPML file in Download, for any app'),
            onTap: () => _export(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.file_open_outlined),
            title: const Text('Import subscriptions'),
            subtitle: const Text('From an OPML file of any podcast app'),
            onTap: () => _import(context, ref),
          ),
          const _Section('On this device'),
          ListTile(
            leading: const Icon(Icons.folder_open),
            title: const Text('Podcasts folder'),
            subtitle: Text(folder ?? 'None'),
            onTap: () => chooseFolder(context, ref),
          ),
          const _Section('Help'),
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text('Export playback log'),
            subtitle: const Text(
              'What the player did, in Download: to find why playback stopped',
            ),
            onTap: () => _exportLog(context, ref),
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

Future<void> _exportLog(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final folder = await ref.read(exportFolderProvider)();
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final name =
        'podkast-playback-log-${now.year}-${two(now.month)}-${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}.txt';
    final file = File('$folder/$name');
    await file.parent.create(recursive: true);
    await file.writeAsString(await ref.read(playbackLogProvider).read());
    messenger.showSnackBar(
      SnackBar(
        content: Text('Playback log exported to ${folderName(folder)}/$name.'),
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
