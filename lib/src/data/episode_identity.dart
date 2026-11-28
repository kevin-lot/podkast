/// How an episode is identified within its feed. See the README, "Episodes
/// in the database".
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/episode.dart';

/// Prefix of computed identifiers, versioned: a future change of the rule
/// gets a new prefix, so old identifiers can be told apart (and converted).
const computedIdPrefix = 'h1:';

/// Query parameters that only track listeners: dropped before hashing, as
/// some hosts change them on every fetch of the feed.
const _trackingParameters = {'fbclid', 'gclid', 'mc_cid', 'mc_eid', 'ref'};

/// The `<guid>` when the feed gives one, else `h1:` and the SHA-1 of the
/// normalised audio URL and the publication date. The title is left out on
/// purpose: publishers fix typos in titles.
String episodeIdFor({
  required String? guid,
  required Uri audioUrl,
  DateTime? publishedAt,
}) {
  final given = guid?.trim();
  if (given != null && given.isNotEmpty) return given;
  return computedId(audioUrl, publishedAt);
}

String computedId(Uri audioUrl, DateTime? publishedAt) {
  final source =
      '${normalizeAudioUrl(audioUrl)}|'
      '${publishedAt?.toUtc().toIso8601String() ?? ''}';
  return '$computedIdPrefix${sha1.convert(utf8.encode(source))}';
}

/// Lower-case scheme and host, no fragment, no tracking parameters.
Uri normalizeAudioUrl(Uri url) {
  final query = {
    for (final MapEntry(:key, :value) in url.queryParametersAll.entries)
      if (!key.startsWith('utm_') && !_trackingParameters.contains(key))
        key: value,
  };
  // A new Uri, not `replace`: there, a null query means "keep it".
  return Uri(
    scheme: url.scheme.toLowerCase(),
    userInfo: url.userInfo,
    host: url.host.toLowerCase(),
    port: url.hasPort ? url.port : null,
    path: url.path,
    queryParameters: query.isEmpty ? null : query,
  );
}

/// Makes the identifiers of one feed's episodes unique, in feed order:
/// - the same identifier and audio file twice is one episode published
///   twice: the first is kept;
/// - a `<guid>` reused for another audio file (badly made feeds): the later
///   ones get `#` and the computed identifier of their file appended.
List<Episode> uniqueEpisodes(List<Episode> episodes) {
  final audioById = <String, String>{};
  final result = <Episode>[];
  for (final episode in episodes) {
    final audio = normalizeAudioUrl(episode.audioUrl).toString();
    var id = episode.guid;
    final seenAudio = audioById[id];
    if (seenAudio == audio) continue; // Published twice.
    if (seenAudio != null) {
      id = '$id#${computedId(episode.audioUrl, episode.publishedAt)}';
      if (audioById.containsKey(id)) continue;
    }
    audioById[id] = audio;
    result.add(id == episode.guid ? episode : episode.withGuid(id));
  }
  return result;
}
