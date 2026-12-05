/// The full player’s Google Cast button and speaker picker.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../cast/caster.dart';
import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import 'action_icons.dart';
import 'player_actions.dart';

/// Google Cast: pick a speaker, or stop. Hidden on Linux; greyed out for files
/// on the device, because a speaker cannot reach them.
class CastButton extends ConsumerWidget {
  const CastButton({
    super.key,
    required this.playback,
    required this.nowPlaying,
  });

  final Playback playback;
  final NowPlaying nowPlaying;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cast = ref.watch(castStateProvider);
    if (!cast.isSupported) return const SizedBox.shrink();
    final caster = ref.read(casterProvider);
    final speaker = cast.castingTo;
    final enabled = speaker != null || canCast(nowPlaying);
    final button = LabelledIcon(
      active: speaker != null,
      enabled: enabled,
      icon: cast.isConnecting
          ? const CastConnectingIcon()
          : Icon(speaker != null ? Icons.cast_connected : Icons.cast),
      label: speaker?.name ?? 'Cast',
    );
    return Tooltip(
      message: enabled ? 'Cast' : 'Can\u2019t cast episodes on the device',
      child: InkWell(
        borderRadius: LabelledIcon.inkRadius,
        onTap: !enabled
            ? null
            : speaker != null
            ? () => _confirmStop(context, caster, speaker)
            : () => _pickSpeaker(context, caster),
        child: button,
      ),
    );
  }

  Future<void> _pickSpeaker(BuildContext context, Caster caster) async {
    await caster.startDiscovery();
    if (!context.mounted) return;
    final target = await showModalBottomSheet<CastTarget>(
      builder: (context) => Consumer(
        builder: (context, ref, _) => SafeArea(
          child: Column(
            crossAxisAlignment: .stretch,
            mainAxisSize: .min,
            children: [
              const ListTile(title: Text('Play on')),
              if (ref.watch(castStateProvider).targets.isEmpty)
                const ListTile(
                  leading: SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  subtitle: Text('On the same Wi-Fi as this phone'),
                  title: Text('Searching for speakers…'),
                ),
              for (final target in ref.watch(castStateProvider).targets)
                ListTile(
                  leading: const Icon(Icons.speaker),
                  onTap: () => Navigator.of(context).pop(target),
                  subtitle: target.model == null ? null : Text(target.model!),
                  title: Text(target.name),
                ),
            ],
          ),
        ),
      ),
      context: context,
      showDragHandle: true,
    );
    await caster.stopDiscovery();
    if (target == null) return;
    // Hand over: the phone pauses, the speaker starts where we were.
    final from = playback.position.value;
    final wasPlaying = playback.status.value.playing;
    await playback.pause();
    try {
      await caster.cast(target, nowPlaying, from);
    } on Exception catch (e) {
      debugPrint('Cast to ${target.name} failed: $e');
      if (wasPlaying) await playback.play();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\u2019t play on ${target.name}')),
      );
    }
  }

  Future<void> _confirmStop(
    BuildContext context,
    Caster caster,
    CastTarget speaker,
  ) async {
    final stop = await showDialog<bool>(
      builder: (context) => AlertDialog(
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep casting'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stop casting'),
          ),
        ],
        content: const Text('Stop casting and continue on this phone?'),
        title: Text('Playing on ${speaker.name}'),
      ),
      context: context,
    );
    if (stop != true) return;
    // Back on the phone, paused where the speaker was.
    final at = await caster.stopCasting();
    await playback.seek(at);
  }
}
