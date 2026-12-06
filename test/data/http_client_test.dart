import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:podkast/src/data/http_client.dart';

final _url = Uri.parse('https://example.com/a.mp3');

void main() {
  group('TimeoutClient', () {
    const timeout = Duration(milliseconds: 50);

    test('stops a server that never answers', () async {
      final silent = MockClient.streaming(
        (request, _) => Completer<http.StreamedResponse>().future,
      );
      final client = TimeoutClient(silent, timeout: timeout);

      await expectLater(client.get(_url), throwsA(isA<TimeoutException>()));
    });

    test('stops a body that stops sending, and closes it', () async {
      final body = StreamController<List<int>>();
      final client = TimeoutClient(_serving(body.stream), timeout: timeout);
      final response = await client.send(http.Request('GET', _url));
      body.add([1, 2]);

      await expectLater(
        response.stream.toList(),
        throwsA(isA<TimeoutException>()),
      );
      expect(body.hasListener, isFalse);
    });

    test('keeps the address after the redirects', () async {
      final moved = Uri.parse('https://cdn.example.com/a.mp3');
      final redirected = TimeoutClient(_Redirected(moved), timeout: timeout);
      final direct = TimeoutClient(
        _serving(Stream.value([1])),
        timeout: timeout,
      );

      final response = await redirected.send(http.Request('GET', _url));
      final same = await direct.send(http.Request('GET', _url));

      expect((response as http.BaseResponseWithUrl).url, moved);
      expect((same as http.BaseResponseWithUrl).url, _url);
    });

    test('a server that keeps sending is not stopped', () async {
      Stream<List<int>> slow() async* {
        for (var i = 0; i < 4; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          yield [i];
        }
      }

      final client = TimeoutClient(_serving(slow()), timeout: timeout);
      final response = await client.get(_url);
      expect(response.bodyBytes, [0, 1, 2, 3]);
    });
  });

  group('limitedTo', () {
    Future<http.StreamedResponse> respond(
      List<int> bytes, {
      int? contentLength,
    }) => _serving(
      Stream.value(bytes),
      contentLength: contentLength,
    ).send(http.Request('GET', _url));

    test('keeps a body under the limit', () async {
      final response = await respond([1, 2, 3], contentLength: 3);
      expect(await response.bytesUpTo(10), [1, 2, 3]);
    });

    test('stops a body past the limit', () async {
      final response = await respond([1, 2, 3, 4, 5]);
      await expectLater(
        response.bytesUpTo(4),
        throwsA(isA<BodyTooLarge>().having((e) => e.maxBytes, 'max', 4)),
      );
    });

    test('a compressed body is longer than its Content-Length', () async {
      // The client uncompresses gzip: the Content-Length is the size on the
      // wire, smaller than the body read (the feeds of Ausha, Anchor).
      final response = await TimeoutClient(
        MockClient.streaming(
          (request, _) async => http.StreamedResponse(
            Stream.value([1, 2, 3, 4, 5]),
            200,
            contentLength: 3,
            headers: {'content-encoding': 'gzip'},
          ),
        ),
      ).send(http.Request('GET', _url));
      // Unknown, for every reader (the download progress too).
      expect(response.contentLength, isNull);
      expect(await response.bytesUpTo(10), [1, 2, 3, 4, 5]);
    });

    test('stops a server that sends more than it said', () async {
      final response = await respond([1, 2, 3, 4, 5], contentLength: 3);
      await expectLater(
        response.bytesUpTo(10),
        throwsA(isA<BodyTooLarge>().having((e) => e.maxBytes, 'max', 3)),
      );
    });
  });
}

/// Answers with [body], announcing [contentLength].
http.Client _serving(Stream<List<int>> body, {int? contentLength}) =>
    MockClient.streaming(
      (request, _) async =>
          http.StreamedResponse(body, 200, contentLength: contentLength),
    );

/// Answers like a server reached after a redirect to [url].
class _Redirected extends http.BaseClient {
  _Redirected(this.url);

  final Uri url;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      StreamedResponseWithUrl(Stream.value([1]), 200, url: url);
}
