/// How an episode is identified within its feed. See design/podkast/architecture.md,
/// "How data is kept".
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

String computedId(Uri audioUrl, DateTime? publishedAt) {
  final source =
      '${normalizeAudioUrl(audioUrl)}|'
      '${publishedAt?.toUtc().toIso8601String() ?? ''}';
  return '$computedIdPrefix${sha1.convert(utf8.encode(source))}';
}

/// The `<guid>`, or `h1:` and a SHA-1 of the audio URL and the date. Not
/// the title: publishers fix typos in titles.
String episodeIdFor({
  required Uri audioUrl,
  required String? guid,
  DateTime? publishedAt,
}) {
  final given = guid?.trim();
  if (given != null && given.isNotEmpty) return given;
  return computedId(audioUrl, publishedAt);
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
    host: url.host.toLowerCase(),
    path: url.path,
    port: url.hasPort ? url.port : null,
    queryParameters: query.isEmpty ? null : query,
    scheme: url.scheme.toLowerCase(),
    userInfo: url.userInfo,
  );
}

/// Makes the identifiers of one feed unique. A duplicate is dropped. A reused
/// `<guid>` gets `#` and the identifier of its file.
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
