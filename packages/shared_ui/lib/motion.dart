/// The system setting that removes animations, for each app.
library;

import 'package:material_ui/material_ui.dart';

/// The system "remove animations" setting is on.
bool animationsOff(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Honours the system "remove animations" setting.
Duration motionDuration(BuildContext context, Duration duration) =>
    animationsOff(context) ? Duration.zero : duration;
