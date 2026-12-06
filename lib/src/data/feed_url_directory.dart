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

/// A show, and the address of its feed after the redirects.
typedef _Found = ({Podcast show, Uri finalUrl});

/// Search by address: the address of a feed gives its show. It finds the
/// shows that no directory lists. Other terms go to [_inner].
class FeedUrlDirectory implements PodcastDirectory {
  FeedUrlDirectory(this._inner, {required this._http});

  static const _unreachableError = FeedException(
    'Could not reach this address.',
  );

  final PodcastDirectory _inner;
  final http.Client _http;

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

  /// The show of the feed at [url]. It keeps the asked address: a redirect
  /// can be temporary.
  Future<_Found> _podcastAt(Uri url) async {
    final feed = await _get(url);
    try {
      return (show: await _parse(feed.body, url), finalUrl: feed.url);
    } on FeedException {
      throw const FeedException('No podcast feed at this address.');
    }
  }

  /// A network failure, in words for the user. The details go to the log.
  static FeedException _unreachable(Exception error) {
    debugPrint('Feed address failed: $error');
    return _unreachableError;
  }
}
