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

  /// The same episode under another identifier (see `uniqueEpisodes`).
  Episode withGuid(String guid) => Episode(
    guid: guid,
    title: title,
    audioUrl: audioUrl,
    mimeType: mimeType,
    sizeInBytes: sizeInBytes,
    description: description,
    publishedAt: publishedAt,
    duration: duration,
    imageUrl: imageUrl,
    link: link,
  );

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

  factory Episode.fromJson(Map<String, Object?> json) => Episode(
    guid: json['guid']! as String,
    title: json['title']! as String,
    audioUrl: Uri.parse(json['audioUrl']! as String),
    mimeType: json['mimeType'] as String?,
    sizeInBytes: json['sizeInBytes'] as int?,
    description: json['description'] as String?,
    publishedAt: switch (json['publishedAt']) {
      final String date => DateTime.tryParse(date),
      _ => null,
    },
    duration: switch (json['durationMs']) {
      final int ms => Duration(milliseconds: ms),
      _ => null,
    },
    imageUrl: switch (json['imageUrl']) {
      final String url => Uri.tryParse(url),
      _ => null,
    },
    link: switch (json['link']) {
      final String url => Uri.tryParse(url),
      _ => null,
    },
  );

  @override
  bool operator ==(Object other) => other is Episode && other.guid == guid;

  @override
  int get hashCode => guid.hashCode;

  @override
  String toString() => 'Episode($title, $audioUrl)';
}
