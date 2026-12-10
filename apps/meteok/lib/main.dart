import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/providers.dart';
import 'src/ui/rain_screen.dart';

void main() => runApp(const ProviderScope(retry: noRetry, child: MeteokApp()));

ThemeData _theme(Brightness brightness) => ThemeData(
  colorScheme: .fromSeed(brightness: brightness, seedColor: Colors.blue),
);

/// The app: one screen, the rain of the next hour where the phone is.
class MeteokApp extends StatelessWidget {
  const MeteokApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    darkTheme: _theme(.dark),
    home: const RainScreen(),
    theme: _theme(.light),
    title: 'Meteok',
  );
}
