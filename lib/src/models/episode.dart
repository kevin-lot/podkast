import 'chapter.dart';

/// The key of an episode across tables (progress, downloads, episodes):
/// its feed and its identifier within the feed.
String episodeKey(Uri feedUrl, String guid) => '$feedUrl#$guid';

/// A single podcast episode, read from an RSS `<item>`.
class Episode {
  const Episode({
    required this.guid,
    required this.title,
    required this.audioUrl,
    this.mimeType,
    this.sizeInBytes,
    this.description,
    this.publishedAt,
    this.duration,
    this.imageUrl,
    this.link,
    this.chapters = const [],
    this.chaptersUrl,
  });

  /// Identifier within the feed: the `<guid>`, else a computed `h1:` one
  /// (see `episodeIdFor`).
  final String guid;
  final String title;
  final Uri audioUrl;
  final String? mimeType;
  final int? sizeInBytes;
  final String? description;
  final DateTime? publishedAt;
  final Duration? duration;
  final Uri? imageUrl;
  final Uri? link;

  /// Inline in the feed (Podlove Simple Chapters), in the order of their
  /// start.
  final List<Chapter> chapters;

  /// The Podcasting 2.0 chapters file (JSON), read when the episode plays.
  final Uri? chaptersUrl;

  /// For storage (database rows).
  Map<String, Object?> toJson() => {
    'guid': guid,
    'title': title,
    'audioUrl': audioUrl.toString(),
    'mimeType': ?mimeType,
    'sizeInBytes': ?sizeInBytes,
    'description': ?description,
    'publishedAt': ?publishedAt?.toUtc().toIso8601String(),
    'durationMs': ?duration?.inMilliseconds,
    'imageUrl': ?imageUrl?.toString(),
    'link': ?link?.toString(),
  };

  @override
  String toString() => 'Episode($title, $audioUrl)';

  factory Episode.fromJson(Map<String, Object?> json) => Episode(
    audioUrl: Uri.parse(json['audioUrl']! as String),
    description: json['description'] as String?,
    duration: switch (json['durationMs']) {
      final int ms => Duration(milliseconds: ms),
      _ => null,
    },
    guid: json['guid']! as String,
    imageUrl: switch (json['imageUrl']) {
      final String url => Uri.tryParse(url),
      _ => null,
    },
    link: switch (json['link']) {
      final String url => Uri.tryParse(url),
      _ => null,
    },
    mimeType: json['mimeType'] as String?,
    publishedAt: switch (json['publishedAt']) {
      final String date => DateTime.tryParse(date),
      _ => null,
    },
    sizeInBytes: json['sizeInBytes'] as int?,
    title: json['title']! as String,
  );

  @override
  bool operator ==(Object other) => other is Episode && other.guid == guid;

  @override
  int get hashCode => guid.hashCode;

  /// The same episode under another identifier (see `uniqueEpisodes`).
  Episode withGuid(String guid) => Episode(
    audioUrl: audioUrl,
    chapters: chapters,
    chaptersUrl: chaptersUrl,
    description: description,
    duration: duration,
    guid: guid,
    imageUrl: imageUrl,
    link: link,
    mimeType: mimeType,
    publishedAt: publishedAt,
    sizeInBytes: sizeInBytes,
    title: title,
  );
}
