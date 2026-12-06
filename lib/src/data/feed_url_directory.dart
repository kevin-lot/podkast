import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/podcast.dart';
import 'http_client.dart';
import 'podcast_index_client.dart';
import 'rss_feed.dart';

/// A name, then a value in double quotes, in single quotes or alone.
final _attribute = RegExp(
  r'''([\w-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))''',
);
final _linkTag = RegExp(r'<link\b[^>]*>', caseSensitive: false);

/// Search by address: a feed, or the web page of a show, gives that show.
/// It finds the shows that no directory lists. Other terms go to [_inner].
class FeedUrlDirectory implements PodcastDirectory {
  FeedUrlDirectory(this._inner, {required this._http});

  final PodcastDirectory _inner;
  final http.Client _http;

  /// The RSS feeds that the HTML [page] at [pageUrl] announces.
  @visibleForTesting
  static List<Uri> announcedFeeds(String page, Uri pageUrl) => [
    for (final tag in _linkTag.allMatches(page))
      if (_rssHref(_attributes(tag[0]!)) case final String href)
        ?_resolve(pageUrl, href),
  ];

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async {
    final url = webAddress(term);
    if (url == null) return _inner.search(term, max: max);
    if (term.contains('://')) return [await _podcastAt(url)];
    // "dr.house" can be a name: search the directories too.
    final (found, listed) = await (
      _podcastAt(url).then<Podcast?>((p) => p, onError: (Object _) => null),
      _inner.search(term, max: max),
    ).wait;
    if (found == null) return listed;
    return [found, ...listed.where((p) => p.feedUrl != found.feedUrl)];
  }

  @override
  Future<List<Podcast>> trending({int max = 30}) => _inner.trending(max: max);

  /// [term] as a web address, or null. Without a scheme, it is https.
  @visibleForTesting
  static Uri? webAddress(String term) {
    final text = term.trim();
    if (text.contains(RegExp(r'\s'))) return null;
    final url = Uri.tryParse(text.contains('://') ? text : 'https://$text');
    if (url == null || !{'http', 'https'}.contains(url.scheme)) return null;
    if (!RegExp(r'\.[a-z]{2,}$').hasMatch(url.host)) return null;
    return url;
  }

  /// The attributes of an HTML [tag], with lowercase names.
  static Map<String, String> _attributes(String tag) => {
    for (final match in _attribute.allMatches(tag))
      match[1]!.toLowerCase(): match[2] ?? match[3] ?? match[4] ?? '',
  };

  Future<({String body, Uri url})> _get(Uri url) async {
    final request = http.Request('GET', url)
      ..headers['User-Agent'] = PodcastIndexClient.userAgent;
    final response = await _http.send(request);
    if (response.statusCode != 200) {
      await response.stream.listen(null).cancel();
      throw FeedException(
        'Could not load this address (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    final List<int> bytes;
    try {
      bytes = await response.bytesUpTo(maxFeedBytes);
    } on BodyTooLarge {
      throw const FeedException('This address sends too much data.');
    }
    final body = utf8.decode(bytes, allowMalformed: true);
    return (body: body, url: response.request?.url ?? url);
  }

  static Future<Podcast> _parse(String body, Uri feedUrl) async {
    // Off the UI's isolate: a long-running show's feed is megabytes of XML.
    final feed = await Isolate.run(() => parseRssFeed(body, feedUrl: feedUrl));
    final show = feed.podcast;
    return Podcast(
      artworkUrl: show.artworkUrl,
      author: show.author,
      description: show.description,
      episodeCount: feed.episodes.isEmpty ? null : feed.episodes.length,
      feedUrl: show.feedUrl,
      lastEpisodeAt: feed.episodes.firstOrNull?.publishedAt,
      link: show.link,
      title: show.title,
    );
  }

  /// The show of the feed at [url], or of the first feed that the page at
  /// [url] announces.
  Future<Podcast> _podcastAt(Uri url) async {
    final page = await _get(url);
    try {
      return await _parse(page.body, url);
    } on FeedException {
      final feeds = announcedFeeds(page.body, page.url);
      if (feeds.isEmpty) {
        throw const FeedException('No podcast feed at this address.');
      }
      final feed = await _get(feeds.first);
      return _parse(feed.body, feeds.first);
    }
  }

  static Uri? _resolve(Uri pageUrl, String href) {
    final url = Uri.tryParse(href.trim().replaceAll('&amp;', '&'));
    if (url == null) return null;
    return pageUrl.resolveUri(url);
  }

  /// The href of a `<link rel="alternate" type="application/rss+xml">`.
  static String? _rssHref(Map<String, String> attributes) {
    final rel = (attributes['rel'] ?? '').toLowerCase().split(' ');
    final type = (attributes['type'] ?? '').toLowerCase().trim();
    if (!rel.contains('alternate') || type != 'application/rss+xml') {
      return null;
    }
    return attributes['href'];
  }
}
