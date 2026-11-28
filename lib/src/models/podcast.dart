/// A podcast directory a search result came from.
enum DirectorySource {
  apple('Apple'),
  podcastIndex('Podcast Index');

  const DirectorySource(this.label);

  final String label;
}

/// A podcast show, as returned by a directory or read from its RSS feed.
class Podcast {
  const Podcast({
    required this.title,
    required this.feedUrl,
    this.id,
    this.itunesId,
    this.author,
    this.description,
    this.artworkUrl,
    this.link,
    this.episodeCount,
    this.lastEpisodeAt,
    this.foundBy = const {},
  });

  /// Podcast Index feed id, when the podcast came from the directory.
  final int? id;

  /// Apple Podcasts id, when known (for its ratings).
  final int? itunesId;
  final String title;
  final Uri feedUrl;
  final String? author;
  final String? description;
  final Uri? artworkUrl;
  final Uri? link;

  /// What a directory says of the feed, to tell search results apart (the
  /// same show is often listed under several feeds). Not stored.
  final int? episodeCount;
  final DateTime? lastEpisodeAt;

  /// The directories that found it, for search results. Not stored.
  final Set<DirectorySource> foundBy;

  /// Builds a [Podcast] from a Podcast Index `feed` object.
  factory Podcast.fromPodcastIndex(Map<String, dynamic> json) {
    final artwork = _nonEmpty(json['artwork']) ?? _nonEmpty(json['image']);
    return Podcast(
      id: json['id'] as int?,
      itunesId: switch (json['itunesId']) {
        final int id when id > 0 => id,
        _ => null,
      },
      title: _nonEmpty(json['title']) ?? 'Untitled podcast',
      feedUrl: Uri.parse(json['url'] as String),
      author: _nonEmpty(json['author']) ?? _nonEmpty(json['ownerName']),
      description: _nonEmpty(json['description']),
      artworkUrl: artwork == null ? null : Uri.tryParse(artwork),
      link: switch (_nonEmpty(json['link'])) {
        final String link => Uri.tryParse(link),
        null => null,
      },
      episodeCount: switch (json['episodeCount']) {
        final int count when count > 0 => count,
        _ => null,
      },
      lastEpisodeAt: switch (json['newestItemPubdate']) {
        final int seconds when seconds > 0 =>
          DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
        _ => null,
      },
      foundBy: const {DirectorySource.podcastIndex},
    );
  }

  /// Builds a [Podcast] from an iTunes Search result, or null without a
  /// feed URL (Apple lists some shows it doesn't give the feed of).
  static Podcast? fromItunes(Map<String, dynamic> json) {
    final feed = _uri(_nonEmpty(json['feedUrl']));
    if (feed == null || !feed.hasScheme) return null;
    final artwork =
        _nonEmpty(json['artworkUrl600']) ?? _nonEmpty(json['artworkUrl100']);
    return Podcast(
      itunesId: switch (json['collectionId']) {
        final int id when id > 0 => id,
        _ => null,
      },
      title: _nonEmpty(json['collectionName']) ?? 'Untitled podcast',
      feedUrl: feed,
      author: _nonEmpty(json['artistName']),
      artworkUrl: artwork == null ? null : Uri.tryParse(artwork),
      episodeCount: switch (json['trackCount']) {
        final int count when count > 0 => count,
        _ => null,
      },
      lastEpisodeAt: switch (json['releaseDate']) {
        final String date => DateTime.tryParse(date),
        _ => null,
      },
      foundBy: const {DirectorySource.apple},
    );
  }

  /// This podcast, also found as [other] by another directory: keeps its
  /// details, takes [other]'s Apple id when it had none.
  Podcast foundAlsoAs(Podcast other) => Podcast(
    title: title,
    feedUrl: feedUrl,
    id: id,
    itunesId: itunesId ?? other.itunesId,
    author: author,
    description: description,
    artworkUrl: artworkUrl,
    link: link,
    episodeCount: episodeCount ?? other.episodeCount,
    lastEpisodeAt: lastEpisodeAt ?? other.lastEpisodeAt,
    foundBy: {...foundBy, ...other.foundBy},
  );

  /// For storage (database rows).
  Map<String, Object?> toJson() => {
    'title': title,
    'feedUrl': feedUrl.toString(),
    'id': ?id,
    'itunesId': ?itunesId,
    'author': ?author,
    'description': ?description,
    'artworkUrl': ?artworkUrl?.toString(),
    'link': ?link?.toString(),
  };

  factory Podcast.fromJson(Map<String, Object?> json) => Podcast(
    title: json['title']! as String,
    feedUrl: Uri.parse(json['feedUrl']! as String),
    id: json['id'] as int?,
    itunesId: json['itunesId'] as int?,
    author: json['author'] as String?,
    description: json['description'] as String?,
    artworkUrl: _uri(json['artworkUrl']),
    link: _uri(json['link']),
  );

  @override
  bool operator ==(Object other) =>
      other is Podcast && other.feedUrl == feedUrl;

  @override
  int get hashCode => feedUrl.hashCode;

  @override
  String toString() => 'Podcast($title, $feedUrl)';
}

String? _nonEmpty(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

Uri? _uri(Object? value) => value is String ? Uri.tryParse(value) : null;
