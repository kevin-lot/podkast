import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/playback/playback_log.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('podkast_log_'));
  tearDown(() => temp.deleteSync(recursive: true));

  final at = DateTime(2026, 12, 2, 21, 48, 3, 250);

  test('timestamped lines in the file, the one before kept', () async {
    final path = '${temp.path}/logs/playback.log';
    final log = PlaybackLog(path, maxBytes: 80, clock: () => at);
    log
      ..add('load "Episode" at 00:00')
      ..add('state ready')
      ..add('pause at 12:03');

    final text = await log.read();
    expect(text, startsWith('2026-12-02T21:48:03.250 load "Episode" at 00:00'));
    expect(text.trim().split('\n'), hasLength(3));
    // Full past 80 bytes: the first lines moved to the file before.
    expect(File('$path.1').existsSync(), isTrue);
    expect(text.indexOf('load'), lessThan(text.indexOf('pause')));
  });

  test('in memory: lines kept, nothing written', () async {
    final log = PlaybackLog.memory(clock: () => at)..add('play at 01:00');
    expect(log.lines, ['2026-12-02T21:48:03.250 play at 01:00']);
    expect(await log.read(), '${log.lines.single}\n');
  });

  test('positions as the log shows them', () {
    expect(logPosition(const Duration(seconds: 63)), '01:03');
    expect(
      logPosition(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
  });
}
