import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meteok/main.dart';

void main() {
  testWidgets('the app opens on its screen', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MeteokApp()));
    expect(find.text('Meteok'), findsOneWidget);
  });
}
