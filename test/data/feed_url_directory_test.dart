import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:podkast/src/data/feed_url_directory.dart';
import 'package:podkast/src/data/podcast_index_client.dart';
import 'package:podkast/src/data/rss_feed.dart';
import 'package:podkast/src/models/podcast.dart';

const _feed = '''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel>
  <title>Relire Tintin</title>
  <item><title>Episode 1</title><guid>1</guid>
    <pubDate>Sun, 06 Dec 2026 12:34:58 GMT</pubDate>
    <enclosure url="https://a.fr/1.mp3" type="audio/mpeg" length="1"/></item>
</channel></rss>''';

const _page = '''<html><head>
<LINK href="/rss?a=1&amp;b=2" rel="alternate" type="application/rss+xml" title="Feed" />
</head><body>Relire Tintin</body></html>''';

void main() {
  final listed = Podcast(
    feedUrl: Uri.parse('https://listed.fr/feed'),
    title: 'Listed',
  );

  FeedUrlDirectory directory(Map<String, String> pages, {List<Uri>? asked}) =>
      FeedUrlDirectory(
        _Directory([listed]),
        http: MockClient((request) async {
          asked?.add(request.url);
          final body = pages[request.url.toString()];
          if (body == null) return http.Response('', 404);
          return http.Response(body, 200);
        }),
      );

  group('webAddress', () {
    test('reads an address, with or without a scheme', () {
      expect(
        FeedUrlDirectory.webAddress(' https://relire-tintin.lepodcast.fr/ '),
        Uri.parse('https://relire-tintin.lepodcast.fr/'),
      );
      expect(
        FeedUrlDirectory.webAddress('relire-tintin.lepodcast.fr'),
        Uri.parse('https://relire-tintin.lepodcast.fr'),
      );
    });

    test('ignores words, other schemes and hosts without a domain', () {
      for (final term in [
        'relire tintin',
        'tintin',
        'ftp://a.fr/rss',
        'v1.2',
        'https://localhost/rss',
      ]) {
        expect(FeedUrlDirectory.webAddress(term), isNull, reason: term);
      }
    });
  });

  test('announcedFeeds keeps the RSS alternates, resolved on the page', () {
    expect(
      FeedUrlDirectory.announcedFeeds(
        '$_page<link rel="stylesheet" href="a.css">'
        "<link rel='alternate' type='application/atom+xml' href='/atom'>",
        Uri.parse('https://relire-tintin.lepodcast.fr/'),
      ),
      [Uri.parse('https://relire-tintin.lepodcast.fr/rss?a=1&b=2')],
    );
  });

  test('a feed address gives its show, with its episodes', () async {
    final results = await directory({'https://a.fr/rss': _feed})
        .search('https://a.fr/rss');

    expect(results, hasLength(1));
    expect(results.single.title, 'Relire Tintin');
    expect(results.single.feedUrl, Uri.parse('https://a.fr/rss'));
    expect(results.single.episodeCount, 1);
    expect(results.single.lastEpisodeAt, DateTime.utc(2026, 12, 6, 12, 34, 58));
  });

  test('a web page gives the show of the feed it announces', () async {
    final results = await directory({
      'https://a.fr/': _page,
      'https://a.fr/rss?a=1&b=2': _feed,
    }).search('https://a.fr/');

    expect(results.single.feedUrl, Uri.parse('https://a.fr/rss?a=1&b=2'));
  });

  test('an address without a feed tells why', () async {
    expect(
      directory({'https://a.fr/': '<html></html>'}).search('https://a.fr/'),
      throwsA(
        isA<FeedException>().having(
          (e) => e.message,
          'message',
          'No podcast feed at this address.',
        ),
      ),
    );
    expect(
      directory({}).search('https://a.fr/'),
      throwsA(isA<FeedException>().having((e) => e.statusCode, 'code', 404)),
    );
  });

  test('without a scheme, the show comes first, then the directory', () async {
    final found = await directory({'https://a.fr/rss': _feed})
        .search('a.fr/rss');
    final notFound = await directory({}).search('dr.house');

    expect(found.map((p) => p.title), ['Relire Tintin', 'Listed']);
    expect(notFound.map((p) => p.title), ['Listed']);
  });

  test('other terms go to the directory, without a request', () async {
    final asked = <Uri>[];
    final results = await directory({}, asked: asked).search('relire tintin');

    expect(results.map((p) => p.title), ['Listed']);
    expect(asked, isEmpty);
  });
}

class _Directory implements PodcastDirectory {
  _Directory(this.results);

  final List<Podcast> results;

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async => results;

  @override
  Future<List<Podcast>> trending({int max = 30}) async => results;
}
