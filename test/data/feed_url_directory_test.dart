import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:podkast/src/data/feed_url_directory.dart';
import 'package:podkast/src/data/http_client.dart';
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
      expect(
        FeedUrlDirectory.webAddress('a.fr/rss'),
        Uri.parse('https://a.fr/rss'),
      );
    });

    test('reads IP addresses and internationalised domains', () {
      for (final (term, url) in [
        ('http://192.168.1.10/feed.xml', 'http://192.168.1.10/feed.xml'),
        ('xn--80ak6aa92e.xn--p1ai/rss', 'https://xn--80ak6aa92e.xn--p1ai/rss'),
        ('https://пример.рф/rss', 'https://xn--e1afmkfd.xn--p1ai/rss'),
        ('пример.рф/rss', 'https://xn--e1afmkfd.xn--p1ai/rss'),
      ]) {
        expect(FeedUrlDirectory.webAddress(term), Uri.parse(url), reason: term);
      }
    });

    test('without a scheme, a name with one dot is not an address', () {
      for (final term in ['mr.robot', 'relire-tintin.le', 'a.fr/']) {
        expect(FeedUrlDirectory.webAddress(term), isNull, reason: term);
      }
    });

    test('ignores words, other schemes and hosts without a domain', () {
      for (final term in [
        'relire tintin',
        'tintin',
        'ftp://a.fr/rss',
        'v1.2',
        'https://localhost/rss',
        '%FF.fr/rss',
      ]) {
        expect(FeedUrlDirectory.webAddress(term), isNull, reason: term);
      }
    });
  });

  test('announcedFeeds keeps the RSS alternates, resolved on the page', () {
    expect(
      FeedUrlDirectory.announcedFeeds(
        '$_page<link rel="stylesheet" href="a.css">'
        "<link rel='alternate' type='application/atom+xml' href='/atom'>"
        '<link rel="alternate" type="application/rss+xml" href="feed://a/rss">',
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

  group('a feed that redirects', () {
    final client = _Client((request) async {
      if (request.url.toString() != 'https://a.fr/rss') {
        return http.StreamedResponse(const Stream.empty(), 404);
      }
      return StreamedResponseWithUrl(
        Stream.value(_feed.codeUnits),
        200,
        url: listed.feedUrl,
      );
    });

    test('keeps the asked address: the redirect can be temporary', () async {
      final results = await FeedUrlDirectory(
        _Directory(const []),
        http: client,
      ).search('https://a.fr/rss');

      expect(results.single.feedUrl, Uri.parse('https://a.fr/rss'));
    });

    test('hides the directory copy of its new address', () async {
      final results = await FeedUrlDirectory(
        _Directory([listed]),
        http: client,
      ).search('a.fr/rss');

      expect(results.map((p) => p.title), ['Relire Tintin']);
    });
  });

  test('a web page gives the show of the feed it announces', () async {
    final results = await directory({
      'https://a.fr/': _page,
      'https://a.fr/rss?a=1&b=2': _feed,
    }).search('https://a.fr/');

    expect(results.single.feedUrl, Uri.parse('https://a.fr/rss?a=1&b=2'));
  });

  test(
    'a page that redirects announces feeds relative to its new address',
    () async {
      final client = _Client((request) async {
        final url = request.url.toString();
        if (url == 'https://a.fr/show') {
          return StreamedResponseWithUrl(
            Stream.value(_page.codeUnits),
            200,
            url: Uri.parse('https://cdn.fr/shows/x/'),
          );
        }
        if (url == 'https://cdn.fr/rss?a=1&b=2') {
          return http.StreamedResponse(Stream.value(_feed.codeUnits), 200);
        }
        return http.StreamedResponse(const Stream.empty(), 404);
      });
      final results = await FeedUrlDirectory(
        _Directory(const []),
        http: client,
      ).search('https://a.fr/show');

      expect(results.single.feedUrl, Uri.parse('https://cdn.fr/rss?a=1&b=2'));
    },
  );

  test('a network failure or a broken feed tells it simply', () async {
    final offline = FeedUrlDirectory(
      _Directory(const []),
      http: MockClient((_) => throw http.ClientException('offline')),
    );
    final broken = directory({
      'https://a.fr/': _page,
      'https://a.fr/rss?a=1&b=2': '<rss>',
    });

    await expectLater(
      offline.search('https://a.fr/'),
      throwsA(
        isA<FeedException>().having(
          (e) => e.message,
          'message',
          'Could not reach this address.',
        ),
      ),
    );
    await expectLater(
      broken.search('https://a.fr/'),
      throwsA(
        isA<FeedException>().having(
          (e) => e.message,
          'message',
          'The podcast feed of this address is broken.',
        ),
      ),
    );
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
    final notFound = await directory({}).search('a.fr/rss');

    expect(found.map((p) => p.title), ['Relire Tintin', 'Listed']);
    expect(notFound.map((p) => p.title), ['Listed']);
    // A missing feed stays missing: the cache can keep it.
    expect(notFound, isNot(isA<PartialResults>()));
  });

  test('without a scheme, a network failure is not kept', () async {
    Future<List<Podcast>> search(http.Client client) =>
        FeedUrlDirectory(_Directory([listed]), http: client).search('a.fr/rss');

    final offline = await search(
      MockClient((_) => throw http.ClientException('offline')),
    );
    final down = await search(MockClient((_) async => http.Response('', 503)));
    final busy = await search(MockClient((_) async => http.Response('', 429)));

    for (final results in [offline, down, busy]) {
      expect(results, isA<PartialResults>());
      expect(results.map((p) => p.title), ['Listed']);
    }
  });

  test('without a scheme, a directory error keeps its type', () async {
    final failing = FeedUrlDirectory(
      _Failing(const PodcastIndexException('down', statusCode: 401)),
      http: MockClient((_) async => http.Response('', 404)),
    );

    await expectLater(
      failing.search('a.fr/rss'),
      throwsA(isA<PodcastIndexException>()),
    );
  });

  test('partial directory results stay partial', () async {
    final results = await FeedUrlDirectory(
      _Directory(PartialResults([listed])),
      http: MockClient((_) async => http.Response(_feed, 200)),
    ).search('a.fr/rss');

    expect(results, isA<PartialResults>());
    expect(results.map((p) => p.title), ['Relire Tintin', 'Listed']);
  });

  test('other terms go to the directory, without a request', () async {
    final asked = <Uri>[];
    final results = await directory({}, asked: asked).search('relire tintin');

    expect(results.map((p) => p.title), ['Listed']);
    expect(asked, isEmpty);
  });
}

/// A client that sends its responses as they are: MockClient drops their URL.
class _Client extends http.BaseClient {
  _Client(this.answer);

  final Future<http.StreamedResponse> Function(http.BaseRequest) answer;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      answer(request);
}

class _Directory implements PodcastDirectory {
  _Directory(this.results);

  final List<Podcast> results;

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async => results;

  @override
  Future<List<Podcast>> trending({int max = 30}) async => results;
}

class _Failing implements PodcastDirectory {
  _Failing(this.error);

  final Object error;

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async =>
      throw error;

  @override
  Future<List<Podcast>> trending({int max = 30}) async => throw error;
}
