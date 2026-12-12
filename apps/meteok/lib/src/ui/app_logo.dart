/// The logo of the app, and the logo that turns while the app waits.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_ui/motion.dart';

/// The Meteok icon, as on the launcher (sources in `assets/icon/`).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 32});

  static const asset = 'assets/icon/meteok.png';

  /// The middle of the gradient of `meteok.svg`: under the icon, its edge
  /// blends in. It is also the seed of the theme. A test checks it.
  static const color = Color(0xFF2A4C7C);

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    asset,
    // Keep the layout if the asset is ever missing.
    errorBuilder: (_, _, _) => Icon(
      Icons.umbrella,
      color: ColorScheme.of(context).primary,
      size: size,
    ),
    filterQuality: .medium,
    height: size,
    semanticLabel: 'Meteok',
    width: size,
  );
}

/// [child] turns while [turning]. When it stops, it ends its turn. Without
/// animations, it does not turn.
class Turning extends StatefulWidget {
  const Turning({super.key, required this.child, required this.turning});

  final Widget child;

  final bool turning;

  @override
  State<Turning> createState() => _TurningState();
}

class _TurningState extends State<Turning> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    duration: const Duration(seconds: 1),
    vsync: this,
  );

  /// The animation repeats, and does not only end its turn.
  var _turning = false;

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _turn, child: widget.child);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(Turning oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _follow() {
    if (animationsOff(context)) {
      _turn.value = 0;
      _turning = false;
      return;
    }
    if (widget.turning == _turning) return;
    _turning = widget.turning;
    // A full turn shows the same logo: it stops with no jump.
    if (!_turning) {
      unawaited(_turn.forward());
      return;
    }
    if (_turn.value == 1) _turn.value = 0;
    unawaited(_turn.repeat());
  }
}
