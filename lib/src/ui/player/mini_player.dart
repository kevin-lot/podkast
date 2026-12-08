/// The compact player bar under each screen (portrait).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../../providers/services.dart';
import '../../providers/state.dart';
import '../artwork.dart';
import '../motion.dart';
import '../podcast_colors.dart';
import '../queue_flight.dart';
import 'controls.dart';
import 'player_screen.dart';

/// The compact player, docked at the bottom of a screen. A tap opens the full
/// player; a drag up moves it with the finger.
class MiniPlayer extends ConsumerStatefulWidget {
  const MiniPlayer({super.key});

  @override
  ConsumerState<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends ConsumerState<MiniPlayer> {
  /// The part of the height past which a slow drag opens the player.
  static const _openAt = 0.4;

  /// Upward fling speed (logical px/s) that opens the full player.
  static const _openVelocity = 250.0;

  /// The sheet drawn above the screen while the finger moves it. Not a
  /// route: a push cancels the pointers, and so the drag.
  OverlayEntry? _preview;

  /// The sheet's position while the finger moves it, 0 closed to 1 open. The
  /// open route disposes of it, because the mini player can go first.
  AnimationController? _sheet;

  @override
  Widget build(BuildContext context) {
    final playback = ref.watch(playbackProvider);
    final nowPlaying = ref.watch(nowPlayingProvider);
    final colors = Theme.of(context).colorScheme;
    final idle = nowPlaying == null;

    return Material(
      color: colors.surfaceContainer,
      child: SafeArea(
        top: false,
        child: GestureDetector(
          // Drag up to open: the player follows the finger.
          onVerticalDragCancel: idle ? null : _dragCancelled,
          onVerticalDragEnd: idle ? null : _dragEnded,
          onVerticalDragStart: idle ? null : _dragStarted,
          onVerticalDragUpdate: idle ? null : _dragMoved,
          child: InkWell(
            onTap: idle ? null : _open,
            child: Column(
              mainAxisSize: .min,
              children: [
                if (idle)
                  // Same height as the progress bar.
                  const SizedBox(height: 2)
                else
                  PlaybackProgressBar(playback: playback),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: _Swap(
                          id: nowPlaying,
                          child: Row(
                            children: [
                              PlayedOutline(
                                builder: (side) => FlightTarget(
                                  child: Artwork(
                                    size: side,
                                    url: nowPlaying?.artworkUrl,
                                  ),
                                ),
                                size: 56,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: idle
                                    ? const IdleTitles()
                                    : NowPlayingTitles(
                                        nowPlaying: nowPlaying,
                                        playback: playback,
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      TransportButtons(playback: playback),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _removePreview();
    _sheet?.dispose();
    super.dispose();
  }

  void _dragCancelled() {
    _sheet?.value = 0;
    _removePreview();
  }

  Future<void> _dragEnded(DragEndDetails details) async {
    final sheet = _sheet;
    if (_preview == null || sheet == null) return;
    final velocity = details.primaryVelocity ?? 0;
    final open =
        velocity < -_openVelocity ||
        velocity <= _openVelocity && sheet.value > _openAt;
    if (open) {
      // The route goes on from this position.
      _removePreview();
      _open();
      return;
    }
    await sheet.reverse();
    _removePreview();
  }

  void _dragMoved(DragUpdateDetails details) {
    final sheet = _sheet;
    if (_preview == null || sheet == null) return;
    final height = MediaQuery.sizeOf(context).height;
    sheet.value -= (details.primaryDelta ?? 0) / height;
  }

  void _dragStarted(DragStartDetails _) {
    final sheet = _sheet ??= _newSheet();
    sheet.value = 0;
    final preview = _preview = OverlayEntry(
      builder: (_) => _SheetPreview(sheet: sheet),
    );
    Overlay.of(context).insert(preview);
  }

  /// A sheet on the navigator's ticker: it lives as long as the route.
  AnimationController _newSheet() =>
      BottomSheet.createAnimationController(Navigator.of(context))
        ..duration = motionDuration(context, const Duration(milliseconds: 250))
        ..reverseDuration = motionDuration(
          context,
          const Duration(milliseconds: 200),
        );

  /// Opens the player, from where the sheet is.
  void _open() {
    final sheet = _sheet ?? _newSheet();
    _sheet = null;
    Navigator.of(context).push(PlayerScreen.route(context, controller: sheet));
  }

  void _removePreview() {
    _preview?.remove();
    _preview?.dispose();
    _preview = null;
  }
}

/// The player's sheet at [sheet] of its height, as its route draws it.
class _SheetPreview extends StatelessWidget {
  const _SheetPreview({required this.sheet});

  final Animation<double> sheet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final barrier = theme.bottomSheetTheme.modalBarrierColor ?? Colors.black54;
    final top = MediaQuery.paddingOf(context).top;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: sheet,
        builder: (context, child) => Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(
                color: barrier.withValues(alpha: barrier.a * sheet.value),
              ),
            ),
            Positioned.fill(
              top: top,
              child: FractionalTranslation(
                translation: Offset(0, 1 - sheet.value.clamp(0, 1)),
                child: child,
              ),
            ),
          ],
        ),
        child: BottomSheet(
          backgroundColor: theme.colorScheme.surface,
          builder: (_) => MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: NowPlayingColors(child: PlayerScreen(sheet: sheet)),
          ),
          enableDrag: false,
          onClosing: () {},
          showDragHandle: true,
        ),
      ),
    );
  }
}

/// At a change of episode, the old one goes down out of the bar and the new
/// one comes up.
class _Swap extends StatelessWidget {
  const _Swap({required this.child, required this.id});

  static const duration = Duration(milliseconds: 350);

  final Widget child;

  /// The episode shown; null: nothing.
  final NowPlaying? id;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSwitcher(
      duration: motionDuration(context, duration),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: KeyedSubtree(key: ValueKey(id), child: child),
    ),
  );
}
