import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../models/episode.dart';
import '../models/podcast.dart';
import 'episode_identity.dart';
import 'http_client.dart';
import 'podcast_index_client.dart' show PodcastIndexClient;

const _itunesNs = 'http://www.itunes.com/dtds/podcast-1.0.dtd';
const _contentNs = 'http://purl.org/rss/1.0/modules/content/';

/// A parsed RSS feed: the show metadata and its episodes, newest first.
class PodcastFeed {
  const PodcastFeed({
    required this.podcast,
    required this.episodes,
    this.cachedAt,
  });

  final Podcast podcast;
  final List<Episode> episodes;

  /// For a stored feed: when it was last read from the network.
  final DateTime? cachedAt;
}

/// The outcome of a conditional feed download.
sealed class FeedFetch {
  const FeedFetch();
}

/// The feed changed (or no validators were sent): its content, and the
/// validators to send next time.
class FeedFetched extends FeedFetch {
  const FeedFetched(this.feed, {this.etag, this.lastModified});

  final PodcastFeed feed;
  final String? etag;
  final String? lastModified;
}

/// HTTP 304: unchanged since the validators sent.
class FeedNotModified extends FeedFetch {
  const FeedNotModified();
}

/// Downloads a feed, conditionally: with the `ETag` and `Last-Modified` of
/// the previous response, an unchanged feed costs a body-less 304.
abstract interface class FeedFetcher {
  Future<FeedFetch> fetchFeed(
    Uri feedUrl, {
    String? etag,
    String? lastModified,
  });
}

class FeedException implements Exception {
  const FeedException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'FeedException: $message';
}

/// Downloads and parses podcast RSS feeds.
class RssFeedClient implements FeedFetcher {
  RssFeedClient({http.Client? httpClient})
    : _http = httpClient ?? newHttpClient();

  final http.Client _http;

  @override
  Future<FeedFetch> fetchFeed(
    Uri feedUrl, {
    String? etag,
    String? lastModified,
  }) async {
    final request = http.Request('GET', feedUrl)
      ..headers.addAll({
        'User-Agent': PodcastIndexClient.userAgent,
        'If-None-Match': ?etag,
        'If-Modified-Since': ?lastModified,
      });
    final response = await _http.send(request);
    if (response.statusCode != 200) {
      // The body is not read: drop it, and the connection.
      await response.stream.listen(null).cancel();
    }
    if (response.statusCode == 304) return const FeedNotModified();
    if (response.statusCode != 200) {
      throw FeedException(
        'Could not load feed (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }
    // Off the UI's isolate: a long-running show's feed is megabytes of XML.
    // Feeds are almost always UTF-8, but servers often omit the charset.
    final Uint8List bytes;
    try {
      bytes = await response.bytesUpTo(maxFeedBytes);
    } on BodyTooLarge {
      throw const FeedException('Feed too large');
    }
    final feed = await Isolate.run(
      () => parseRssFeed(
        utf8.decode(bytes, allowMalformed: true),
        feedUrl: feedUrl,
      ),
    );
    return FeedFetched(
      feed,
      etag: response.headers['etag'],
      lastModified: response.headers['last-modified'],
    );
  }

  void close() => _http.close();
}

/// Parses an RSS 2.0 podcast feed (with iTunes extensions).
PodcastFeed parseRssFeed(String xml, {required Uri feedUrl}) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(xml);
  } on XmlException catch (e) {
    throw FeedException('Invalid XML: ${e.message}');
  }

  final channel = document.findAllElements('channel').firstOrNull;
  if (channel == null) throw const FeedException('Not an RSS feed');

  final channelImage =
      _uri(_itunes(channel, 'image')?.getAttribute('href')) ??
      _uri(channel.getElement('image')?.getElement('url')?.innerText);

  final podcast = Podcast(
    title: _text(channel, 'title') ?? 'Untitled podcast',
    feedUrl: feedUrl,
    author: _itunesText(channel, 'author'),
    description:
        _text(channel, 'description') ?? _itunesText(channel, 'summary'),
    artworkUrl: channelImage,
    link: _uri(_text(channel, 'link')),
  );

  // Identifiers made unique in feed order, before sorting.
  final episodes = uniqueEpisodes([
    for (final item in channel.findElements('item'))
      ?_parseEpisode(item, fallbackImage: channelImage),
  ])..sort(_newestFirst);

  return PodcastFeed(podcast: podcast, episodes: episodes);
}

Episode? _parseEpisode(XmlElement item, {Uri? fallbackImage}) {
  final enclosure = item.getElement('enclosure');
  final audioUrl = _uri(enclosure?.getAttribute('url'));
  if (audioUrl == null) return null; // Not playable: skip it.

  final publishedAt = parseRfc822Date(_text(item, 'pubDate'));
  return Episode(
    guid: episodeIdFor(
      guid: _text(item, 'guid'),
      audioUrl: audioUrl,
      publishedAt: publishedAt,
    ),
    title: _text(item, 'title') ?? 'Untitled episode',
    audioUrl: audioUrl,
    mimeType: enclosure?.getAttribute('type'),
    sizeInBytes: int.tryParse(enclosure?.getAttribute('length') ?? ''),
    description:
        _text(item, 'encoded', namespace: _contentNs) ??
        _text(item, 'description') ??
        _itunesText(item, 'summary'),
    publishedAt: publishedAt,
    duration: parseItunesDuration(_itunesText(item, 'duration')),
    imageUrl:
        _uri(_itunes(item, 'image')?.getAttribute('href')) ?? fallbackImage,
    link: _uri(_text(item, 'link')),
  );
}

int _newestFirst(Episode a, Episode b) {
  final da = a.publishedAt, db = b.publishedAt;
  if (da == null && db == null) return 0;
  if (da == null) return 1;
  if (db == null) return -1;
  return db.compareTo(da);
}

XmlElement? _itunes(XmlElement parent, String name) =>
    parent.findElements(name, namespaceUri: _itunesNs).firstOrNull;

String? _itunesText(XmlElement parent, String name) =>
    _text(parent, name, namespace: _itunesNs);

String? _text(XmlElement parent, String name, {String? namespace}) {
  final element = namespace == null
      ? parent.getElement(name)
      : parent.findElements(name, namespaceUri: namespace).firstOrNull;
  final text = element?.innerText.trim();
  return text == null || text.isEmpty ? null : text;
}

/// An `http` or `https` URL, else null: a feed from the network must not
/// point the player or the artwork at a local file (`file:`) or at another
/// protocol of the player (`data:`, `ytdl:`). See spec/security-audit.md.
Uri? _uri(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.isScheme('http') && !uri.isScheme('https')) {
    return null;
  }
  return uri;
}

/// The longest duration kept: more is a broken feed.
const _maxDuration = Duration(hours: 1000);

/// Parses `<itunes:duration>`: `HH:MM:SS`, `MM:SS` or plain seconds. Null
/// for garbage, `NaN`, `Infinity` or more than [_maxDuration].
Duration? parseItunesDuration(String? value) {
  if (value == null) return null;
  final parts = value.trim().split(':');
  if (parts.length > 3) return null;
  var seconds = 0;
  for (final part in parts) {
    final n = num.tryParse(part);
    if (n == null || !n.isFinite || n < 0) return null;
    if (n > _maxDuration.inSeconds) return null;
    seconds = seconds * 60 + n.floor();
  }
  if (seconds > _maxDuration.inSeconds) return null;
  return Duration(seconds: seconds);
}

final _rfc822 = RegExp(
  r'^(?:[A-Za-z]{3},?\s+)?(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{2,4})\s+'
  r'(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([+-]\d{4}|[A-Za-z]+)?$',
);

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, //
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

const _zones = {
  'UT': 0, 'GMT': 0, 'Z': 0, 'UTC': 0, //
  'EST': -5, 'EDT': -4, 'CST': -6, 'CDT': -5,
  'MST': -7, 'MDT': -6, 'PST': -8, 'PDT': -7,
};

/// Parses an RFC 822 date as used by `<pubDate>`, returning UTC.
///
/// Falls back to ISO 8601, which some feeds use despite the spec.
DateTime? parseRfc822Date(String? value) {
  if (value == null) return null;
  final match = _rfc822.firstMatch(value.trim());
  if (match == null) return DateTime.tryParse(value.trim())?.toUtc();

  final month = _months[match[2]!.toLowerCase()];
  if (month == null) return null;
  var year = int.parse(match[3]!);
  if (year < 100) year += year < 70 ? 2000 : 1900;

  final zone = match[7];
  Duration offset;
  if (zone == null) {
    offset = Duration.zero;
  } else if (zone.startsWith('+') || zone.startsWith('-')) {
    final sign = zone.startsWith('-') ? -1 : 1;
    offset = Duration(
      hours: sign * int.parse(zone.substring(1, 3)),
      minutes: sign * int.parse(zone.substring(3, 5)),
    );
  } else {
    offset = Duration(hours: _zones[zone.toUpperCase()] ?? 0);
  }

  return DateTime.utc(
    year,
    month,
    int.parse(match[1]!),
    int.parse(match[4]!),
    int.parse(match[5]!),
    int.parse(match[6] ?? '0'),
  ).subtract(offset);
}
