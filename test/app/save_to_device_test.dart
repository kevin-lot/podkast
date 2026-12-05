/// Saving a whole podcast into the device folder, from its page.
library;

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('podkast_save_'));
  tearDown(() => root.deleteSync(recursive: true));

  /// File I/O only progresses in real time.
  Future<void> settleIo(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> openSaveDialog(WidgetTester tester) async {
    await pumpApp(
      tester,
      downloadClient: MockClient(
        (_) async => http.Response.bytes(List.filled(1024, 7), 200),
      ),
      library: (db) =>
          fakeLibrary(db: db, folder: MemoryFolderPreference(root.path)),
    );
    await openDartWeekly(tester);
    await tester.tap(find.byTooltip('Save to computer'));
    await settleIo(
      tester,
      () => find.byType(AlertDialog).evaluate().isNotEmpty,
    );
  }

  const folder = 'Dart Weekly';
  final saved = find.textContaining('2 episodes saved to');

  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  testWidgets('asks first, then saves every episode into the folder', (
    tester,
  ) async {
    await openSaveDialog(tester);
    expect(find.textContaining('2 episodes, about'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    await settleIo(tester, () => saved.evaluate().isNotEmpty);

    expect(saved, findsOneWidget);
    final files = Directory(
      '${root.path}/$folder',
    ).listSync().map((f) => f.uri.pathSegments.last).toList()..sort();
    expect(files, [
      '2026-11-13 - Records and patterns.mp3',
      '2026-11-20 - Null safety deep dive.mp3',
    ]);
  }, variant: linux);

  testWidgets('cancelled: nothing saved', (tester) async {
    await openSaveDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(Directory('${root.path}/$folder').existsSync(), isFalse);
  }, variant: linux);

  testWidgets('not on the phone', (tester) async {
    await pumpApp(tester);
    await openDartWeekly(tester);
    expect(find.byTooltip('Save to computer'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
