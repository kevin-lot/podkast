import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:podkast/src/data/episode_identity.dart';
import 'package:podkast/src/data/rss_feed.dart';

final _feedUrl = Uri.parse('https://example.com/feed.xml');

const _feed = '''
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"
     xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"
     xmlns:content="http://purl.org/rss/1.0/modules/content/">
  <channel>
    <title>Example Show</title>
    <link>https://example.com</link>
    <description>A show about examples &amp; tests.</description>
    <itunes:author>Jane Doe</itunes:author>
    <itunes:image href="https://example.com/show.jpg"/>
    <item>
      <title>Episode 1</title>
      <guid isPermaLink="false">ep-1</guid>
      <pubDate>Mon, 02 Nov 2026 08:00:00 +0100</pubDate>
      <enclosure url="https://example.com/ep1.mp3" type="audio/mpeg" length="1234"/>
      <itunes:duration>01:02:03</itunes:duration>
      <description>Plain description</description>
      <content:encoded><![CDATA[<p>Rich <b>notes</b></p>]]></content:encoded>
    </item>
    <item>
      <title>Episode 2</title>
      <pubDate>Tue, 24 Nov 2026 10:30:00 GMT</pubDate>
      <enclosure url="https://example.com/ep2.mp3" type="audio/mpeg"/>
      <itunes:duration>1800</itunes:duration>
      <itunes:image href="https://example.com/ep2.jpg"/>
    </item>
    <item>
      <title>Trailer without audio</title>
    </item>
  </channel>
</rss>
''';

void main() {
  group('parseRssFeed', () {
    final feed = parseRssFeed(_feed, feedUrl: _feedUrl);

    test('reads channel metadata', () {
      final podcast = feed.podcast;
      expect(podcast.title, 'Example Show');
      expect(podcast.feedUrl, _feedUrl);
      expect(podcast.author, 'Jane Doe');
      expect(podcast.description, 'A show about examples & tests.');
      expect(podcast.artworkUrl, Uri.parse('https://example.com/show.jpg'));
      expect(podcast.link, Uri.parse('https://example.com'));
    });

    test('keeps playable episodes, newest first', () {
      expect(feed.episodes.map((e) => e.title), ['Episode 2', 'Episode 1']);
    });

    test('reads episode fields', () {
      final ep1 = feed.episodes.last;
      expect(ep1.guid, 'ep-1');
      expect(ep1.audioUrl, Uri.parse('https://example.com/ep1.mp3'));
      expect(ep1.mimeType, 'audio/mpeg');
      expect(ep1.sizeInBytes, 1234);
      expect(ep1.duration, const Duration(hours: 1, minutes: 2, seconds: 3));
      expect(ep1.publishedAt, DateTime.utc(2026, 11, 2, 7));
      expect(ep1.description, '<p>Rich <b>notes</b></p>');
      expect(ep1.imageUrl, Uri.parse('https://example.com/show.jpg'));
    });

    test('without a guid, a computed one from audio URL and date', () {
      final ep2 = feed.episodes.first;
      expect(
        ep2.guid,
        computedId(Uri.parse('https://example.com/ep2.mp3'), ep2.publishedAt),
      );
      expect(ep2.imageUrl, Uri.parse('https://example.com/ep2.jpg'));
      expect(ep2.duration, const Duration(minutes: 30));
    });

    test('rejects invalid documents', () {
      expect(
        () => parseRssFeed('<html><body/></html>', feedUrl: _feedUrl),
        throwsA(isA<FeedException>()),
      );
      expect(
        () => parseRssFeed('not xml <', feedUrl: _feedUrl),
        throwsA(isA<FeedException>()),
      );
    });
  });

  group('parseItunesDuration', () {
    test('accepts HH:MM:SS, MM:SS and seconds', () {
      expect(parseItunesDuration('1:00:00'), const Duration(hours: 1));
      expect(
        parseItunesDuration('42:05'),
        const Duration(minutes: 42, seconds: 5),
      );
      expect(parseItunesDuration('90'), const Duration(seconds: 90));
      expect(parseItunesDuration('90.7'), const Duration(seconds: 90));
    });

    test('rejects garbage', () {
      expect(parseItunesDuration(null), isNull);
      expect(parseItunesDuration('soon'), isNull);
      expect(parseItunesDuration('1:2:3:4'), isNull);
    });
  });

  group('parseRfc822Date', () {
    test('handles offsets, named zones and missing parts', () {
      expect(
        parseRfc822Date('Tue, 24 Nov 2026 10:30:00 -0500'),
        DateTime.utc(2026, 11, 24, 15, 30),
      );
      expect(
        parseRfc822Date('24 Nov 2026 10:30 PST'),
        DateTime.utc(2026, 11, 24, 18, 30),
      );
      expect(
        parseRfc822Date('Tue, 24 Nov 26 10:30:00 GMT'),
        DateTime.utc(2026, 11, 24, 10, 30),
      );
    });

    test('falls back to ISO 8601', () {
      expect(
        parseRfc822Date('2026-11-24T10:30:00Z'),
        DateTime.utc(2026, 11, 24, 10, 30),
      );
      expect(parseRfc822Date('yesterday'), isNull);
    });
  });

  group('RssFeedClient', () {
    test('fetches and parses, with the validators to send next', () async {
      late http.BaseRequest asked;
      final client = RssFeedClient(
        httpClient: MockClient((request) async {
          asked = request;
          return http.Response.bytes(
            _feed.codeUnits,
            200,
            headers: {'etag': '"v1"', 'last-modified': 'Thu, 26 Nov 2026'},
          );
        }),
      );
      final result = await client.fetchFeed(_feedUrl);
      expect(asked.headers.containsKey('If-None-Match'), isFalse);
      final fetched = result as FeedFetched;
      expect(fetched.feed.episodes, hasLength(2));
      expect(fetched.etag, '"v1"');
      expect(fetched.lastModified, 'Thu, 26 Nov 2026');
    });

    test('asks "changed since?" and understands 304', () async {
      late http.BaseRequest asked;
      final client = RssFeedClient(
        httpClient: MockClient((request) async {
          asked = request;
          return http.Response('', 304);
        }),
      );
      final result = await client.fetchFeed(
        _feedUrl,
        etag: '"v1"',
        lastModified: 'Thu, 26 Nov 2026',
      );
      expect(result, isA<FeedNotModified>());
      expect(asked.headers['If-None-Match'], '"v1"');
      expect(asked.headers['If-Modified-Since'], 'Thu, 26 Nov 2026');
    });

    test('reports HTTP errors', () async {
      final client = RssFeedClient(
        httpClient: MockClient((_) async => http.Response('', 404)),
      );
      await expectLater(
        client.fetchFeed(_feedUrl),
        throwsA(isA<FeedException>()),
      );
    });
  });
}
