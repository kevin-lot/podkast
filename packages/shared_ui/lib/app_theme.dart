/// The theme of the apps: only the seed of the colors changes.
library;

import 'package:material_ui/material_ui.dart';

import 'layout.dart';
import 'motion.dart';

/// The new screen fades in from the right, as on Android 14; predictive back
/// stays.
const pageTransitions = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: ReducibleTransitions(
      PredictiveBackPageTransitionsBuilder(),
    ),
  },
);

/// The frame of the sheets, from the bottom and from the left: the corners
/// and the handle. Their colours come from the colour scheme.
const sheetTheme = BottomSheetThemeData(
  dragHandleSize: Size(32, 4),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
);

/// Above the finger: below, the thumb hides them. Below only when there is
/// no room above, for example in the top bar.
const tooltips = TooltipThemeData(preferBelow: false, verticalOffset: 32);

/// The theme of an app, with its own color: [seed].
ThemeData appTheme({required Brightness brightness, required Color seed}) =>
    ThemeData(
      bottomSheetTheme: sheetTheme,
      colorScheme: .fromSeed(brightness: brightness, seedColor: seed),
      navigationBarTheme: const NavigationBarThemeData(height: bottomBarHeight),
      pageTransitionsTheme: pageTransitions,
      tooltipTheme: tooltips,
    );

/// [inner]'s transitions, none when the system removes animations.
class ReducibleTransitions extends PageTransitionsBuilder {
  const ReducibleTransitions(this.inner);

  final PageTransitionsBuilder inner;

  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final delegated = inner.delegatedTransition;
    if (delegated == null) return null;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) {
      if (animationsOff(context)) return child;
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
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (animationsOff(context)) return child;
    return inner.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
