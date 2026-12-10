/// The app logo and the colours around it.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:podkast/src/ui/app_logo.dart';

void main() {
  test('the disc colour is the middle of the icon gradient', () {
    final svg = File('assets/icon/podkast.svg').readAsStringSync();
    final stops = RegExp('stop-color="#([0-9A-Fa-f]{6})"')
        .allMatches(svg)
        .map((m) => Color(0xFF000000 | int.parse(m[1]!, radix: 16)))
        .toList();
    expect(stops, hasLength(2));

    final middle = Color.lerp(stops.first, stops.last, 0.5)!;
    // Near enough that no ring shows around the icon.
    for (final (got, want) in [
      (AppLogo.color.r, middle.r),
      (AppLogo.color.g, middle.g),
      (AppLogo.color.b, middle.b),
    ]) {
      expect(got, moreOrLessEquals(want, epsilon: 16 / 255));
    }
  });
}
