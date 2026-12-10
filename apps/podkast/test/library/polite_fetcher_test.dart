import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:podkast/src/library/polite_fetcher.dart';

void main() {
  late Directory temp;
  late List<Uri> fetched;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('polite_fetcher_test');
    fetched = [];
  });
  tearDown(() => temp.delete(recursive: true));

  /// Answers [status] the first [refusals] times, then the path.
  http.Client answering(int status, {int refusals = 1 << 30}) {
    var refused = 0;
    return MockClient((request) async {
      fetched.add(request.url);
      if (refused < refusals) {
        refused++;
        return http.Response('', status);
      }
      return http.Response(request.url.path, 200);
    });
  }

  FetchSession session(http.Client client, {List<Duration>? retryDelays}) =>
      PoliteFetcher(
        httpClient: client,
        pause: Duration.zero,
        retryDelays: retryDelays ?? [Duration.zero],
      ).session();

  File file() => File('${temp.path}/out');
  final first = Uri.parse('https://cdn.net/1.mp3');
  final second = Uri.parse('https://cdn.net/2.mp3');

  test('Retry-After: seconds or an HTTP date', () {
    final now = DateTime.utc(2026, 11, 29, 14);
    expect(PoliteFetcher.retryAfter('120', now), const Duration(minutes: 2));
    expect(
      PoliteFetcher.retryAfter('Sun, 29 Nov 2026 14:05:00 GMT', now),
      const Duration(minutes: 5),
    );
    expect(PoliteFetcher.retryAfter('soon', now), isNull);
    expect(PoliteFetcher.retryAfter(null, now), isNull);
  });

  test('a busy server is tried again, then the file is written', () async {
    await session(answering(503, refusals: 1)).fetch(first, file());

    expect(fetched, [first, first]);
    expect(file().readAsStringSync(), '/1.mp3');
  });

  test('a server still refusing (429) is left for the session', () async {
    final fetching = session(answering(429));

    await expectLater(
      fetching.fetch(first, file()),
      throwsA(isA<HostLimited>()),
    );
    await expectLater(
      fetching.fetch(second, file()),
      throwsA(isA<HostLimited>()),
    );
    // The second file isn't asked for.
    expect(fetched, [first, first]);
  });

  test('a missing file (404) is not tried again', () async {
    await expectLater(
      session(answering(404)).fetch(first, file()),
      throwsA(isA<FetchRefused>()),
    );
    expect(fetched, [first]);
  });

  test('cancel ends a wait at once', () async {
    late final FetchSession fetching;
    fetching = PoliteFetcher(
      httpClient: answering(429),
      pause: Duration.zero,
      retryDelays: [const Duration(minutes: 1)],
    ).session(onWait: (until) => until == null ? null : fetching.cancel());

    await expectLater(
      fetching.fetch(first, file()).timeout(const Duration(seconds: 5)),
      throwsA(isA<FetchCancelled>()),
    );
    expect(fetching.cancelled, isTrue);
  });
}
