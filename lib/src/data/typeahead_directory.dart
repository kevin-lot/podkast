import '../models/podcast.dart';
import 'podcast_index_client.dart';

/// Makes search work while typing.
///
/// Podcast Index (and Apple) only match whole words: "tout est nul" finds
/// "Tout est nul", but "tout est n" or "tout est nu" don't, since "n" and
/// "nu" aren't words of the title. As the search runs on every pause while
/// typing, the last word is usually incomplete.
///
/// So for several words, this also searches without the last word, keeps the
/// results with a title or author word starting with it, and merges both.
/// Results containing the typed text itself come first. Wrap it around a
/// cached directory: the shorter query repeats while the last word grows.
class TypeaheadDirectory implements PodcastDirectory {
  TypeaheadDirectory(this._inner);

  final PodcastDirectory _inner;

  @override
  Future<List<Podcast>> trending({int max = 30}) => _inner.trending(max: max);

  @override
  Future<List<Podcast>> search(String term, {int max = 30}) async {
    final words = term.trim().split(RegExp(r'\s+'));
    // One word, or a trailing space: the last word is complete.
    if (words.length < 2 || term.endsWith(' ')) {
      return _inner.search(term, max: max);
    }

    final partial = _normalize(words.last);
    final head = words.sublist(0, words.length - 1).join(' ');
    final (exact, broader) = await (
      _inner.search(term, max: max),
      _inner.search(head, max: max * 2),
    ).wait;

    final completions = broader.where(
      (p) =>
          _words('${p.title} ${p.author ?? ''}')
              .any((w) => w.startsWith(partial)),
    );

    final typed = _normalize(term.trim());
    final seen = <Uri>{};
    final merged = [
      for (final podcast in [...exact, ...completions])
        if (seen.add(podcast.feedUrl)) podcast,
    ];
    // Stable: titles containing what was typed first, then the rest.
    final first = merged.where((p) => _normalize(p.title).contains(typed));
    final rest = merged.where((p) => !_normalize(p.title).contains(typed));
    return [...first, ...rest].take(max).toList();
  }

  static String _normalize(String text) => text.toLowerCase().trim();

  /// Words of [text], split on anything that isn't a letter or digit, so
  /// "n'est" gives "n" and "est".
  static Iterable<String> _words(String text) =>
      _normalize(text)
          .split(RegExp(r"[^\p{L}\p{N}]+", unicode: true))
          .where((w) => w.isNotEmpty);
}
