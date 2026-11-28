import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/ui/artwork.dart';
import 'package:podkast/src/ui/podcast_colors.dart';

void main() {
  late ProviderContainer container;

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  Future<ColorScheme> colorsOf(WidgetTester tester, Uri? cover) async =>
      // Image decoding only progresses in real time.
      (await tester.runAsync(
        () => container.read(
          coverColorsProvider(cover, 'Dart Weekly', Brightness.light).future,
        ),
      ))!;

  ColorScheme fromTitle() => ColorScheme.fromSeed(
    seedColor: TitleArtwork.colorOf('Dart Weekly'),
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );

  testWidgets('from the cover, kept for the session', (tester) async {
    final cover = Uri.file(File('test/fixtures/cover.png').absolute.path);

    final scheme = await colorsOf(tester, cover);

    expect(scheme.brightness, Brightness.light);
    expect(scheme.primary, isNot(fromTitle().primary));
    expect(
      container
          .read(coverColorsProvider(cover, 'Dart Weekly', Brightness.light))
          .value,
      same(scheme),
    );
  });

  testWidgets('without a cover, or an unreadable one: the title tile colour', (
    tester,
  ) async {
    expect((await colorsOf(tester, null)).primary, fromTitle().primary);
    final broken = Uri.file(File('test/fixtures/nope.png').absolute.path);
    expect((await colorsOf(tester, broken)).primary, fromTitle().primary);
  });

  test('listening colours: started is the main colour, unplayed softer', () {
    final scheme = fromTitle();
    expect(scheme.started, scheme.primary);
    expect(scheme.unplayed, isNot(scheme.primary));
  });
}
