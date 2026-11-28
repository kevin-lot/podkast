import 'package:material_ui/material_ui.dart';

import '../models/podcast.dart';
import 'formatting.dart';

/// What tells search results apart, the same show being often listed under
/// several feeds: "91 episodes · 25 Nov 2026 · radiofrance-podcast.net"
/// (episode count and last episode, when the directory gave them, and the
/// feed's host).
String resultDetails(Podcast podcast) => [
  if (podcast.episodeCount case final count?)
    count == 1 ? '1 episode' : '$count episodes',
  if (podcast.lastEpisodeAt case final date?) formatDate(date),
  feedHost(podcast.feedUrl),
].join(' · ');

/// The feed's host, without `www.`.
String feedHost(Uri feedUrl) =>
    feedUrl.host.replaceFirst(RegExp('^www\\.'), '');

/// The directories that found a result, one per line, small, at the end of
/// its row.
class FoundBy extends StatelessWidget {
  const FoundBy(this.sources, {super.key});

  final Set<DirectorySource> sources;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      mainAxisAlignment: .center,
      crossAxisAlignment: .end,
      children: [
        for (final source in DirectorySource.values)
          if (sources.contains(source)) Text(source.label, style: style),
      ],
    );
  }
}
