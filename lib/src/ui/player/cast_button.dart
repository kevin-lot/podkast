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

/// Google Cast: pick a speaker, or stop casting. Hidden where casting isn't
/// available (Linux); greyed out for episodes on the device, which a speaker
/// can't reach.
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
      icon: cast.isConnecting
          ? const CastConnectingIcon()
          : Icon(speaker != null ? Icons.cast_connected : Icons.cast),
      label: speaker?.name ?? 'Cast',
      active: speaker != null,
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
        child: enabled ? button : Opacity(opacity: 0.38, child: button),
      ),
    );
  }

  Future<void> _pickSpeaker(BuildContext context, Caster caster) async {
    await caster.startDiscovery();
    if (!context.mounted) return;
    final target = await showModalBottomSheet<CastTarget>(
      context: context,
      showDragHandle: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) => SafeArea(
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            children: [
              const ListTile(title: Text('Play on')),
              if (ref.watch(castStateProvider).targets.isEmpty)
                const ListTile(
                  leading: SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  title: Text('Searching for speakers…'),
                  subtitle: Text('On the same Wi-Fi as this phone'),
                ),
              for (final target in ref.watch(castStateProvider).targets)
                ListTile(
                  leading: const Icon(Icons.speaker),
                  title: Text(target.name),
                  subtitle: target.model == null ? null : Text(target.model!),
                  onTap: () => Navigator.of(context).pop(target),
                ),
            ],
          ),
        ),
      ),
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
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Playing on ${speaker.name}'),
        content: const Text('Stop casting and continue on this phone?'),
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
      ),
    );
    if (stop != true) return;
    // Back on the phone, paused where the speaker was.
    final at = await caster.stopCasting();
    await playback.seek(at);
  }
}
