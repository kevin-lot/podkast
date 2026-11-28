/// The settings, opened from the logo: downloads and the podcasts folder.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
          const _Section('On this device'),
          ListTile(
            leading: const Icon(Icons.folder_open),
            title: const Text('Podcasts folder'),
            subtitle: Text(folder ?? 'None'),
            onTap: () => chooseFolder(context, ref),
          ),
        ],
      ),
    );
  }
}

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
