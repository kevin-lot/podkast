import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/podcast.dart';
import 'http_client.dart';

/// Searches podcasts on Apple Podcasts, through the iTunes Search API.
///
/// No key needed, results ranked by popularity, but:
/// - about 20 requests a minute per IP address, then HTTP 403 or 429;
/// - only podcasts listed on Apple;
/// - results from one country's catalog ([country]).
///
/// Docs: https://performance-partners.apple.com/search-api
abstract interface class PodcastSearch {
  Future<List<Podcast>> search(String term, {int max});
}

class ItunesSearchClient implements PodcastSearch {
  ItunesSearchClient({http.Client? httpClient, this.country = 'fr'})
    : _http = httpClient ?? newHttpClient();

  final http.Client _http;

  /// The storefront searched: rankings differ from one country to the next.
  final String country;

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async {
    final query = term.trim();
    if (query.isEmpty) return const [];
    final response = await _http.get(
      Uri.https('itunes.apple.com', '/search', {
        'term': query,
        'media': 'podcast',
        'entity': 'podcast',
        'country': country,
        // Apple's maximum.
        'limit': '${max.clamp(1, 200)}',
      }),
    );
    if (response.statusCode != 200) {
      throw http.ClientException(
        'iTunes search: HTTP ${response.statusCode}',
        response.request?.url,
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final results = switch (decoded) {
      {'results': final List<dynamic> results} => results,
      _ => const <dynamic>[],
    };
    return [
      for (final result in results.whereType<Map<String, dynamic>>())
        ?Podcast.fromItunes(result),
    ];
  }

  void close() => _http.close();
}
