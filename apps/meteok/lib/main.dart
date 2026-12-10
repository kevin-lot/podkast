import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const ProviderScope(child: MeteokApp()));

ThemeData _theme(Brightness brightness) => ThemeData(
  colorScheme: .fromSeed(brightness: brightness, seedColor: Colors.blue),
);

/// The app: one screen for now (design/meteok/roadmap.md).
class MeteokApp extends StatelessWidget {
  const MeteokApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    darkTheme: _theme(.dark),
    home: const Scaffold(body: Center(child: Text('Meteok'))),
    theme: _theme(.light),
    title: 'Meteok',
  );
}
