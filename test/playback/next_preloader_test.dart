import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:podkast/src/models/episode.dart';
import 'package:podkast/src/models/podcast.dart';
import 'package:podkast/src/playback/next_preloader.dart';
import 'package:podkast/src/playback/playback.dart';

final _podcast = Podcast(
  title: 'Show',
  feedUrl: Uri.parse('https://example.com/feed.xml'),
);

NowPlaying _item(String id) => NowPlaying(
  podcast: _podcast,
  episode: Episode(
    guid: id,
    title: 'Episode $id',
    audioUrl: Uri.parse('https://cdn.example.com/$id.MP3?token=x'),
  ),
);

void main() {
  late Directory temp;
  late List<Uri> fetched;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('next_preloader_test');
    fetched = [];
  });
  tearDown(() => temp.deleteSync(recursive: true));

  /// Serves each path as its content; 404 for "missing".
  NextPreloader preloader({int status = 200}) => NextPreloader(
    directory: temp.path,
    httpClient: MockClient((request) async {
      fetched.add(request.url);
      return http.Response(request.url.path, status);
    }),
  );

  List<String> files() =>
      temp.listSync().map((f) => f.uri.pathSegments.last).toList()..sort();

  test('fetches the next episode into a file, once', () async {
    final next = preloader();
    expect(next.fileFor(_item('a')), isNull);

    expect(next.prepare(_item('a')), isTrue);
    expect(next.prepare(_item('a')), isFalse); // Being fetched.
    await next.pending;

    final file = File.fromUri(next.fileFor(_item('a'))!);
    expect(file.readAsStringSync(), '/a.MP3');
    expect(file.path, endsWith('.mp3'));
    expect(next.prepare(_item('a')), isFalse); // Fetched.
    expect(fetched, hasLength(1));
  });

  test('keeps only the episode in the player and the next one', () async {
    final next = preloader();
    next.prepare(_item('a'));
    await next.pending;
    next.prepare(_item('b'), keep: _item('a'));
    await next.pending;
    expect(files(), hasLength(2));

    // "a" ended: "b" plays, "c" is next.
    next.prepare(_item('c'), keep: _item('b'));
    await next.pending;

    expect(next.fileFor(_item('a')), isNull);
    expect(next.fileFor(_item('b')), isNotNull);
    expect(next.fileFor(_item('c')), isNotNull);
    expect(files(), hasLength(2));
  });

  test('a failed fetch leaves no file and is not tried again', () async {
    final next = preloader(status: 404);
    next.prepare(_item('a'));
    await next.pending;

    expect(next.fileFor(_item('a')), isNull);
    expect(files(), isEmpty);
    expect(next.prepare(_item('a')), isFalse);
    expect(fetched, hasLength(1));
  });
}
