/// Where a podcast's audio files are served from. See [audioHost].
library;

import '../models/episode.dart';

/// The server that holds an audio file: the host of [audioUrl], once past
/// the measurement redirects some feeds put in front of their files
/// (`dts.podtrac.com/redirect.mp3/media.example.com/a.mp3`,
/// `chtbl.com/track/ABC/media.example.com/a.mp3`, …): such a redirect
/// carries the real address in its path, from a segment that is a host name.
/// Without `www.`.
String audioHost(Uri audioUrl) {
  var url = audioUrl;
  while (true) {
    final segments = url.pathSegments;
    // The last segment is the file name ("a.mp3"), never a host.
    final at = segments
        .take(segments.length - 1)
        .toList()
        .indexWhere(_isHostName);
    if (at < 0) break;
    url = Uri(
      scheme: url.scheme,
      host: segments[at],
      pathSegments: segments.sublist(at + 1),
    );
  }
  return url.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
}

/// `media.example.com`, not `redirect.mp3` nor `track`.
bool _isHostName(String segment) =>
    RegExp(
      r'^([a-z0-9-]+\.)+[a-z]{2,}$',
      caseSensitive: false,
    ).hasMatch(segment) &&
    !_audioExtension.hasMatch(segment);

final _audioExtension = RegExp(
  r'\.(mp3|m4a|aac|ogg|opus|wav|flac|mp4)$',
  caseSensitive: false,
);

/// The hosts of [episodes]' audio files, the most used first, with how many
/// episodes each serves.
List<({String host, int episodes})> audioHosts(Iterable<Episode> episodes) {
  final counts = <String, int>{};
  for (final episode in episodes) {
    final host = audioHost(episode.audioUrl);
    if (host.isEmpty) continue;
    counts[host] = (counts[host] ?? 0) + 1;
  }
  final sorted = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [for (final e in sorted) (host: e.key, episodes: e.value)];
}
