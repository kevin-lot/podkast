/// Where a podcast comes from: its feed's server and its audio files'.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/audio_source.dart';
import '../../models/episode.dart';
import '../search_result_details.dart' show feedHost;

/// Two small lines under a podcast's header:
/// - "Feed: podcasts.nova.fr";
/// - "Audio: audio.audiomeans.fr", or, when episodes are spread over
///   several servers, each with its count, the most used first
///   ("Audio: a.com (120) · b.com (3)").
///
/// The audio server is what matters to keep the files: a big host (Acast,
/// Audiomeans, Radio France, …) or the creator's own server, which may go.
class FeedSources extends StatelessWidget {
  const FeedSources({super.key, required this.feedUrl, required this.episodes});

  final Uri feedUrl;
  final List<Episode> episodes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final hosts = audioHosts(episodes);
    final audio = hosts.length == 1
        ? hosts.single.host
        : hosts.map((h) => '${h.host} (${h.episodes})').join(' · ');
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Icon(icon, size: 14, color: style?.color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: style,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          line(Icons.rss_feed, 'Feed: ${feedHost(feedUrl)}'),
          if (hosts.isNotEmpty) line(Icons.audio_file, 'Audio: $audio'),
        ],
      ),
    );
  }
}
