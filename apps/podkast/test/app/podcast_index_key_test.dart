/// The Podcast Index key, entered in the settings.
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/library/podcast_index_key.dart';

import '../support/app_harness.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('entered in the settings, then removed', (tester) async {
    final storage = MemorySecretStorage();
    final store = PodcastIndexKeyStore(storage);
    await pumpApp(tester, podcastIndexKey: store);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not set'), findsOneWidget);

    await tester.tap(find.text('Podcast Index key'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'API key'), 'KEY');
    await tester.enterText(
      find.widgetWithText(TextField, 'API secret'),
      'secret',
    );
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Set: search uses'), findsOneWidget);
    expect(store.credentials?.apiKey, 'KEY');
    expect(storage.values.values, containsAll(['KEY', 'secret']));

    await tester.tap(find.text('Podcast Index key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not set'), findsOneWidget);
    expect(storage.values, isEmpty);
  });
}
