import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/data/itunes_search_client.dart';
import 'package:podkast/src/data/merged_directory.dart';
import 'package:podkast/src/data/podcast_index_client.dart';
import 'package:podkast/src/models/podcast.dart';

Podcast _podcast(String title, String feed, {int? id, int? itunesId}) =>
    Podcast(
      title: title,
      feedUrl: Uri.parse(feed),
      id: id,
      itunesId: itunesId,
      description: id == null ? null : 'From Podcast Index',
    );

class _Search implements PodcastDirectory, PodcastSearch {
  _Search(this.results, {this.error});

  final List<Podcast> results;
  final Object? error;

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async {
    if (error case final error?) throw error;
    return results;
  }

  @override
  Future<List<Podcast>> trending({int max = 30}) async => results;
}

void main() {
  final popular = _podcast('Popular', 'https://a.com/feed', itunesId: 1);
  final both = _podcast('Both', 'https://b.com/feed', itunesId: 2);
  final bothIndexed = _podcast('Both', 'https://b.com/feed', id: 20);
  final sameFeed = _podcast('Same feed', 'http://C.com/feed/', itunesId: 3);
  final sameFeedIndexed = _podcast('Same feed', 'https://c.com/feed', id: 30);
  final byId = _podcast('By id', 'https://d.com/old', itunesId: 4);
  final byIdIndexed = _podcast(
    'By id',
    'https://d.com/new',
    id: 40,
    itunesId: 4,
  );
  final onlyIndexed = _podcast('Only indexed', 'https://e.com/feed', id: 50);

  test("Apple's order first, then Podcast Index alone; duplicates once with "
      "Podcast Index's details and Apple's id", () {
    final merged = MergedDirectory.merge(
      apple: [popular, both, sameFeed, byId],
      index: [onlyIndexed, byIdIndexed, sameFeedIndexed, bothIndexed],
    );

    expect(merged.map((p) => p.title), [
      'Popular',
      'Both',
      'Same feed',
      'By id',
      'Only indexed',
    ]);
    expect(merged[1].id, 20);
    expect(merged[1].itunesId, 2);
    expect(merged[1].description, 'From Podcast Index');
    expect(merged[2].feedUrl, sameFeedIndexed.feedUrl);
    expect(merged[2].itunesId, 3);
    // Matched by Apple id: Podcast Index's (newer) feed URL wins.
    expect(merged[3].feedUrl, byIdIndexed.feedUrl);
  });

  test('one source failing leaves the other', () async {
    final appleDown = MergedDirectory(
      index: _Search([onlyIndexed]),
      apple: _Search(const [], error: Exception('403')),
    );
    expect(await appleDown.search('x'), [onlyIndexed]);

    final indexDown = MergedDirectory(
      index: _Search(const [], error: const PodcastIndexException('keys')),
      apple: _Search([popular]),
    );
    expect(await indexDown.search('x'), [popular]);
  });

  test("both failing gives Podcast Index's error", () async {
    final directory = MergedDirectory(
      index: _Search(const [], error: const PodcastIndexException('keys')),
      apple: _Search(const [], error: Exception('403')),
    );
    await expectLater(
      directory.search('x'),
      throwsA(isA<PodcastIndexException>()),
    );
  });

  test('trending comes from Podcast Index, and the size is kept', () async {
    final directory = MergedDirectory(
      index: _Search([onlyIndexed]),
      apple: _Search([popular, both]),
    );
    expect(await directory.trending(), [onlyIndexed]);
    expect(await directory.search('x', max: 2), [popular, both]);
  });
}
