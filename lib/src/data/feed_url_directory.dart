import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/podcast.dart';
import 'http_client.dart';
import 'podcast_index_client.dart';
import 'punycode.dart';
import 'rss_feed.dart';

/// A name, then a value in double quotes, in single quotes or alone.
final _attribute = RegExp(
  r'''([\w-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))''',
);
final _linkTag = RegExp(r'<link\b[^>]*>', caseSensitive: false);

/// A show, and the address of its feed after the redirects.
typedef _Found = ({Podcast show, Uri finalUrl});

/// Search by address: a feed, or the web page of a show, gives that show.
/// It finds the shows that no directory lists. Other terms go to [_inner].
class FeedUrlDirectory implements PodcastDirectory {
  FeedUrlDirectory(this._inner, {required this._http});

  static const _unreachableError = FeedException(
    'Could not reach this address.',
  );

  final PodcastDirectory _inner;
  final http.Client _http;

  /// The RSS feeds that the HTML [page] at [pageUrl] announces.
  @visibleForTesting
  static List<Uri> announcedFeeds(String page, Uri pageUrl) => [
    for (final tag in _linkTag.allMatches(page))
      if (_rssHref(_attributes(tag[0]!)) case final String href)
        if (_resolve(pageUrl, href) case final url?)
          if (_isWeb(url)) url,
  ];

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async {
    final url = webAddress(term);
    if (url == null) return _inner.search(term, max: max);
    if (term.contains('://')) return [(await _podcastAt(url)).show];
    // "dr.house" can be a name: search the directories too.
    Object? failure;
    final address = _podcastAt(url).then<_Found?>(
      (found) => found,
      onError: (Object error) {
        failure = error;
        return null;
      },
    );
    // Awaited apart, so that a directory error keeps its own type.
    final listed = await _inner.search(term, max: max);
    final found = await address;
    // A network failure may pass: the cache must ask again.
    if (found == null && _isTransient(failure)) return PartialResults(listed);
    if (found == null) return listed;
    final same = {found.show.feedUrl, found.finalUrl};
    final results = [
      found.show,
      ...listed.where((p) => !same.contains(p.feedUrl)),
    ];
    return listed is PartialResults ? PartialResults(results) : results;
  }

  @override
  Future<List<Podcast>> trending({int max = 30}) => _inner.trending(max: max);

  /// [term] as a web address, or null. Without a scheme, it is https.
  @visibleForTesting
  static Uri? webAddress(String term) {
    final text = term.trim();
    if (text.contains(RegExp(r'\s'))) return null;
    final hasScheme = text.contains('://');
    final parsed = Uri.tryParse(hasScheme ? text : 'https://$text');
    if (parsed == null || !_isWeb(parsed)) return null;
    // Dart percent-encodes a Unicode host, but the network needs punycode.
    final String host;
    try {
      host = Uri.decodeComponent(parsed.host);
    } on FormatException {
      return null;
    }
    final url = parsed.replace(host: asciiHost(host));
    // With a scheme, an IP address or a local name with a dot is fine too.
    if (hasScheme) return url.host.contains('.') ? url : null;
    if (!RegExp(r'\.([a-z]{2,}|xn--[a-z0-9-]+)$').hasMatch(url.host)) {
      return null;
    }
    // "mr.robot" is a name: without a path, a host needs two dots.
    final hasPath = url.path.length > 1;
    if (!hasPath && '.'.allMatches(url.host).length < 2) return null;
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
    final http.StreamedResponse response;
    try {
      response = await _http.send(request);
    } on Exception catch (e) {
      throw _unreachable(e);
    }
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
    } on Exception catch (e) {
      throw _unreachable(e);
    }
    final body = utf8.decode(bytes, allowMalformed: true);
    final finalUrl = switch (response) {
      http.BaseResponseWithUrl(:final url) => url,
      _ => url,
    };
    return (body: body, url: finalUrl);
  }

  /// A failure that can pass: the network, or the server for a moment.
  static bool _isTransient(Object? error) => switch (error) {
    FeedException(statusCode: final int code) =>
      code == 408 || code == 429 || code >= 500,
    FeedException() => identical(error, _unreachableError),
    _ => true,
  };

  /// An http or https [url] with a host: the client cannot fetch the others.
  static bool _isWeb(Uri url) =>
      {'http', 'https'}.contains(url.scheme) && url.host.isNotEmpty;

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

  /// The show of the feed at [url], or of the first feed that the page
  /// announces. It keeps the asked address: a redirect can be temporary.
  Future<_Found> _podcastAt(Uri url) async {
    final page = await _get(url);
    try {
      return (show: await _parse(page.body, url), finalUrl: page.url);
    } on FeedException {
      // Not a feed: maybe a web page that announces one.
    }
    final feeds = announcedFeeds(page.body, page.url);
    if (feeds.isEmpty) {
      throw const FeedException('No podcast feed at this address.');
    }
    final feed = await _get(feeds.first);
    try {
      return (show: await _parse(feed.body, feeds.first), finalUrl: feed.url);
    } on FeedException {
      throw const FeedException('The podcast feed of this address is broken.');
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

  /// A network failure, in words for the user. The details go to the log.
  static FeedException _unreachable(Exception error) {
    debugPrint('Feed address failed: $error');
    return _unreachableError;
  }
}
