import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import '../app_version.dart';
import '../models/podcast.dart';
import 'http_client.dart';

/// Credentials for https://api.podcastindex.org.
///
/// Get a free key and secret at https://api.podcastindex.org/signup. The
/// user enters them in the settings (see `PodcastIndexKeyStore`).
class PodcastIndexCredentials {
  const PodcastIndexCredentials({
    required this.apiKey,
    required this.apiSecret,
  });

  final String apiKey;
  final String apiSecret;

  bool get isConfigured => apiKey.isNotEmpty && apiSecret.isNotEmpty;
}

class PodcastIndexException implements Exception {
  const PodcastIndexException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode == null
      ? 'PodcastIndexException: $message'
      : 'PodcastIndexException($statusCode): $message';
}

/// Searches and browses a podcast directory.
abstract interface class PodcastDirectory {
  Future<List<Podcast>> search(String term, {int max});
  Future<List<Podcast>> trending({int max});
}

/// Results with a source missing: one of the directories searched
/// together failed (see `MergedDirectory`). Shown, but not kept: the next
/// search asks both again.
class PartialResults extends UnmodifiableListView<Podcast> {
  PartialResults(super.source);
}

/// Finds a podcast's Apple Podcasts id.
abstract interface class ItunesIdLookup {
  Future<int?> itunesIdFor(Podcast podcast);
}

/// Minimal client for the Podcast Index API (v1.0).
///
/// Docs: https://podcastindex-org.github.io/docs-api/
class PodcastIndexClient implements PodcastDirectory, ItunesIdLookup {
  /// [credentials] gives the key and secret of the moment: the user can
  /// enter or change them while the app runs.
  PodcastIndexClient({
    required this._credentials,
    http.Client? httpClient,
    DateTime Function()? clock,
  }) : _http = httpClient ?? newHttpClient(),
       _clock = clock ?? DateTime.now;

  static final Uri _baseUrl = Uri.https('api.podcastindex.org', '/api/1.0/');

  /// Podcast hosts count downloads by it, and see the version.
  static const String userAgent = 'Podkast/$appVersion';

  final PodcastIndexCredentials? Function() _credentials;
  final http.Client _http;
  final DateTime Function() _clock;

  /// Searches podcasts by title, author or owner.
  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async {
    final query = term.trim();
    if (query.isEmpty) return const [];
    final body = await _get('search/byterm', {'q': query, 'max': '$max'});
    return _feeds(body);
  }

  /// Podcasts currently trending in the index.
  @override
  Future<List<Podcast>> trending({int max = 30}) async {
    final body = await _get('podcasts/trending', {'max': '$max'});
    return _feeds(body);
  }

  /// The Apple id Podcast Index has for [podcast] (by feed id, else by
  /// feed URL), for podcasts saved before ids were kept.
  @override
  Future<int?> itunesIdFor(Podcast podcast) async {
    final body = await switch (podcast.id) {
      final id? => _get('podcasts/byfeedid', {'id': '$id'}),
      null => _get('podcasts/byfeedurl', {'url': podcast.feedUrl.toString()}),
    };
    return switch (body['feed']) {
      {'itunesId': final int id} when id > 0 => id,
      _ => null,
    };
  }

  void close() => _http.close();

  List<Podcast> _feeds(Map<String, dynamic> body) {
    final feeds = body['feeds'] as List<dynamic>? ?? const [];
    return withoutCopies([
      for (final feed in feeds.cast<Map<String, dynamic>>())
        if (feed['url'] is String) Podcast.fromPodcastIndex(feed),
    ]);
  }

  /// Podcast Index lists some shows under several feed URLs serving the
  /// same episodes (Radio France publishes each show at two or three). Those
  /// with the same title, episode count and last episode are one: the first
  /// stays, with an Apple id when one of them has it. Shows told apart by
  /// any of these (a copy on another host with more or fewer episodes)
  /// stay, for the user to choose.
  @visibleForTesting
  static List<Podcast> withoutCopies(List<Podcast> podcasts) {
    final kept = <(String, int, DateTime), int>{};
    final result = <Podcast>[];
    for (final podcast in podcasts) {
      final (count, last) = (podcast.episodeCount, podcast.lastEpisodeAt);
      if (count == null || last == null) {
        result.add(podcast);
        continue;
      }
      final key = (podcast.title.trim().toLowerCase(), count, last);
      final at = kept[key];
      if (at == null) {
        kept[key] = result.length;
        result.add(podcast);
        continue;
      }
      if (result[at].itunesId == null && podcast.itunesId != null) {
        result[at] = result[at].foundAlsoAs(podcast);
      }
    }
    return result;
  }

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> queryParameters,
  ) async {
    final credentials = _credentials();
    if (credentials == null || !credentials.isConfigured) {
      throw const PodcastIndexException(
        'Add your Podcast Index key in the settings.',
      );
    }

    final uri = _baseUrl
        .resolve(path)
        .replace(queryParameters: queryParameters);
    final response = await _http.get(uri, headers: authHeaders(credentials));

    if (response.statusCode != 200) {
      throw PodcastIndexException(
        response.reasonPhrase ?? 'Request failed',
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const PodcastIndexException('Unexpected response format');
    }
    if (decoded['status'] == 'false' || decoded['status'] == false) {
      throw PodcastIndexException(
        decoded['description'] as String? ?? 'Request rejected',
      );
    }
    return decoded;
  }

  /// Headers required by Podcast Index: the Authorization value is
  /// `sha1(apiKey + apiSecret + unixTimeSeconds)` as lowercase hex.
  /// The secret is not sent: only this hash of it.
  Map<String, String> authHeaders(PodcastIndexCredentials credentials) {
    final epoch = (_clock().millisecondsSinceEpoch ~/ 1000).toString();
    final hash = sha1.convert(
      utf8.encode(credentials.apiKey + credentials.apiSecret + epoch),
    );
    return {
      'User-Agent': userAgent,
      'X-Auth-Key': credentials.apiKey,
      'X-Auth-Date': epoch,
      'Authorization': hash.toString(),
    };
  }
}
