import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/local/mp3_duration.dart';

void main() {
  const eight = Duration(seconds: 8);
  final cases = {
    // LAME "Info" frame encoded at 56 kbit/s before 32 kbit/s audio.
    'cbr32_info': eight,
    'mpeg2_cbr32_info': eight,
    'cbr48_id3v24': eight,
    'mpeg25_cbr8': eight,
    // No frame count: computed from the bitrate, minus the ID3v1 tag.
    'cbr128_no_info_id3v1': const Duration(seconds: 4),
    'vbr': eight,
  };

  for (final MapEntry(key: name, value: expected) in cases.entries) {
    test('$name lasts ${expected.inSeconds} s', () {
      final file = File('test/fixtures/durations/$name.mp3');
      // Without an Info header there is no LAME gap to subtract.
      final tolerance = name.contains('no_info') ? 60 : 5;
      expect(mp3Duration(file), _about(expected, toleranceMs: tolerance));
    });
  }

  test('tagged fixtures with an embedded cover', () {
    expect(
      mp3Duration(File('test/fixtures/tagged.mp3')),
      _about(const Duration(seconds: 3)),
    );
  });

  test('returns null for files without MPEG audio', () {
    final temp = Directory.systemTemp.createTempSync('podkast_mp3_');
    addTearDown(() => temp.deleteSync(recursive: true));

    final text = File('${temp.path}/notes.mp3')..writeAsStringSync('hello');
    expect(mp3Duration(text), isNull);
    final empty = File('${temp.path}/empty.mp3')..createSync();
    expect(mp3Duration(empty), isNull);
    expect(mp3Duration(File('${temp.path}/missing.mp3')), isNull);
  });
}

/// Files with a LAME header are exact to the sample; without one, the
/// encoder's padding (up to one frame plus the delay) is included.
Matcher _about(Duration expected, {int toleranceMs = 5}) =>
    isA<Duration>().having(
      (d) => (d - expected).inMilliseconds.abs(),
      'distance from $expected in ms',
      lessThanOrEqualTo(toleranceMs),
    );
