/// The animations of the app; each one honours the system setting that
/// removes animations (see [motionDuration]).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Honours the system "remove animations" setting.
Duration motionDuration(BuildContext context, Duration duration) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false
    ? Duration.zero
    : duration;

/// An [IconButton] whose icon nudges in [direction] (a quick turn and
/// back, with a squeeze) when pressed: the ±10 s buttons.
class NudgeIconButton extends StatefulWidget {
  const NudgeIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconSize,
    this.direction = AxisDirection.right,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double? iconSize;

  /// [AxisDirection.left]: counter-clockwise (back), else clockwise.
  final AxisDirection direction;

  @override
  State<NudgeIconButton> createState() => _NudgeIconButtonState();
}

class _NudgeIconButtonState extends State<NudgeIconButton>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  /// Out to an eighth of a turn, then back.
  late final _turns = TweenSequence([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: 0.125,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 0.125,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 60,
    ),
  ]).animate(_controller);

  late final _scale = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.85), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 0.85, end: 1.0), weight: 60),
  ]).animate(_controller);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _pressed() {
    _controller.duration = motionDuration(
      context,
      const Duration(milliseconds: 320),
    );
    _controller.forward(from: 0);
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final sign = widget.direction == AxisDirection.left ? -1.0 : 1.0;
    return IconButton(
      tooltip: widget.tooltip,
      iconSize: widget.iconSize,
      onPressed: widget.onPressed == null ? null : _pressed,
      icon: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.rotate(
          angle: sign * _turns.value * 2 * math.pi,
          child: Transform.scale(scale: _scale.value, child: child),
        ),
        child: Icon(widget.icon),
      ),
    );
  }
}

/// [icon] that swaps with a quick scale and fade when it changes: play and
/// pause.
class SwapIcon extends StatelessWidget {
  const SwapIcon(this.icon, {super.key, this.size, this.color});

  final IconData icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motionDuration(context, const Duration(milliseconds: 200)),
    switchInCurve: Curves.easeOutBack,
    switchOutCurve: Curves.easeIn,
    transitionBuilder: (child, animation) => ScaleTransition(
      scale: Tween(begin: 0.6, end: 1.0).animate(animation),
      child: FadeTransition(opacity: animation, child: child),
    ),
    child: Icon(icon, key: ValueKey(icon), size: size, color: color),
  );
}

/// The artwork of the podcast [feedUrl], which flies from its tile in the
/// grid to the header of its page, and back. Without animations (see
/// [motionDuration]), it stays in place.
class ArtworkHero extends StatelessWidget {
  const ArtworkHero({super.key, required this.feedUrl, required this.child});

  final Uri feedUrl;
  final Widget child;

  /// One tag for each podcast: a route shows each podcast's artwork once.
  static Object tagOf(Uri feedUrl) => ('artwork', feedUrl);

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return Hero(tag: tagOf(feedUrl), child: child);
  }
}

/// Lets the [Entrance] items under it come in one after the other, in the
/// first [window] of the screen only: an item scrolled to later, or added
/// later, shows at once. With [shuffle], they come in a random order (the
/// podcast grid), else in their order. With [replaysOnResume], they come
/// in again each time the app comes back to the foreground.
class EntranceStagger extends StatefulWidget {
  const EntranceStagger({
    super.key,
    this.replaysOnResume = false,
    this.shuffle,
    required this.child,
  });

  final bool replaysOnResume;
  final math.Random? shuffle;
  final Widget child;

  static const window = Duration(milliseconds: 1000);

  @override
  State<EntranceStagger> createState() => _EntranceStaggerState();
}

class _EntranceStaggerState extends State<EntranceStagger> {
  late final _stagger = _Stagger(widget.shuffle);
  AppLifecycleListener? _lifecycle;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _closeLater();
    if (widget.replaysOnResume) {
      _lifecycle = AppLifecycleListener(onResume: _replay);
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _timer?.cancel();
    _stagger.dispose();
    super.dispose();
  }

  void _closeLater() {
    _timer?.cancel();
    _timer = Timer(EntranceStagger.window, () => _stagger.open = false);
  }

  void _replay() {
    _stagger.replay();
    _closeLater();
  }

  @override
  Widget build(BuildContext context) =>
      _StaggerScope(stagger: _stagger, child: widget.child);
}

/// Whether the items still come in one after the other, and when. It
/// tells the items on screen when they must come in again.
class _Stagger extends ChangeNotifier {
  _Stagger(this._shuffle);

  final math.Random? _shuffle;
  final _steps = <int, int>{};
  var open = true;

  /// The items come in again, in a new random order.
  void replay() {
    _steps.clear();
    open = true;
    notifyListeners();
  }

  /// How many [Entrance.step]s the item [index] waits: its place, or a
  /// random one (the same at each rebuild).
  int stepsOf(int index) {
    final shuffle = _shuffle;
    if (shuffle == null) return math.min(index, Entrance.maxSteps);
    return _steps.putIfAbsent(
      index,
      () => shuffle.nextInt(Entrance.maxSteps + 1),
    );
  }
}

class _StaggerScope extends InheritedWidget {
  const _StaggerScope({required this.stagger, required super.child});

  final _Stagger stagger;

  @override
  bool updateShouldNotify(_StaggerScope oldWidget) => false;
}

/// The item [index] of a list or grid: in the window of its
/// [EntranceStagger], it fades in and rises a little, [step] after the
/// item before. Without a stagger, or without animations, it shows at
/// once.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  static const step = Duration(milliseconds: 70);
  static const duration = Duration(milliseconds: 450);

  /// The items after it come with it: a long list does not keep the last
  /// ones waiting.
  static const maxSteps = 10;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Entrance.duration,
    value: 1,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  _Stagger? _stagger;
  Timer? _wait;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stagger != null) return;
    final stagger = context
        .getInheritedWidgetOfExactType<_StaggerScope>()
        ?.stagger;
    if (stagger == null) return;
    _stagger = stagger..addListener(_enter);
    _enter();
  }

  /// Fades in and rises, after its steps, while the stagger is open.
  void _enter() {
    final stagger = _stagger;
    if (stagger == null || !stagger.open) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _wait?.cancel();
    _controller.value = 0;
    _wait = Timer(Entrance.step * stagger.stepsOf(widget.index), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _stagger?.removeListener(_enter);
    _wait?.cancel();
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.15),
        end: Offset.zero,
      ).animate(_curve),
      child: widget.child,
    ),
  );
}

/// [text] that rolls to its new value, as on a counter: the new one comes
/// from below and pushes the old one up when [value] grows, the other way
/// when it falls.
class RollingText extends StatefulWidget {
  const RollingText(this.text, {super.key, required this.value, this.style});

  final String text;

  /// What [text] shows, as a number: it gives the direction.
  final num value;
  final TextStyle? style;

  static const duration = Duration(milliseconds: 300);

  @override
  State<RollingText> createState() => _RollingTextState();
}

class _RollingTextState extends State<RollingText> {
  var _rises = true;

  @override
  void didUpdateWidget(RollingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text == oldWidget.text) return;
    _rises = widget.value >= oldWidget.value;
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSwitcher(
      duration: motionDuration(context, RollingText.duration),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      // Rebuilt at each change: the old text leaves the right way.
      transitionBuilder: (child, animation) {
        final incoming = child.key == ValueKey(widget.text);
        final below = incoming == _rises;
        return SlideTransition(
          position: Tween(
            begin: Offset(0, below ? 1 : -1),
            end: Offset.zero,
          ).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        );
      },
      child: Text(widget.text, key: ValueKey(widget.text), style: widget.style),
    ),
  );
}

/// An app bar that gives way to another: the new one comes down from above
/// the screen as the old one fades: the bar of a podcast's page and its
/// selection bar. The bars need distinct keys.
class SwitchingAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SwitchingAppBar({super.key, required this.child});

  final PreferredSizeWidget child;

  static const duration = Duration(milliseconds: 320);

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motionDuration(context, duration),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, -1),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    ),
    child: child,
  );
}

/// The transitions between screens: the new screen fades in as it comes
/// from the right, the old one goes left (Android 14's, "fade forwards").
/// The predictive back gesture of Android stays. Linux gets the same
/// transition (its default zooms). Without animations, screens swap at
/// once.
const pageTransitions = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: ReducibleTransitions(
      PredictiveBackPageTransitionsBuilder(),
    ),
    TargetPlatform.linux: ReducibleTransitions(
      FadeForwardsPageTransitionsBuilder(),
    ),
  },
);

/// [inner]'s transitions, none when the system removes animations.
class ReducibleTransitions extends PageTransitionsBuilder {
  const ReducibleTransitions(this.inner);

  final PageTransitionsBuilder inner;

  static bool _reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final delegated = inner.delegatedTransition;
    if (delegated == null) return null;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) {
      if (_reduced(context)) return child;
      return delegated(
        context,
        animation,
        secondaryAnimation,
        allowSnapshotting,
        child,
      );
    };
  }

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_reduced(context)) return child;
    return inner.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}

/// [child] grows in with a small bounce when it first shows: the circles
/// and checks of a selection that starts. (An [AnimatedSwitcher], as in
/// [SwapIcon], does not animate its first child.)
class PopIn extends StatelessWidget {
  const PopIn({super.key, required this.child});

  final Widget child;

  static const duration = Duration(milliseconds: 350);

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: motionDuration(context, duration),
    curve: Curves.easeOutBack,
    builder: (context, scale, child) =>
        Transform.scale(scale: scale, child: child),
    child: child,
  );
}
