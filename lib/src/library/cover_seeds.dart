/// The dominant colour of each cover, kept in the database: see
/// [CoverSeeds].
library;

import '../db/database.dart';

/// The dominant colour (ARGB) of each cover read so far, by artwork URL:
/// the seed of its podcast's colours. Loaded at once when the app starts,
/// so the tiles have their colours in the first frame, without reading
/// the covers again.
class CoverSeeds {
  /// In memory only (tests, or before the database is open).
  CoverSeeds() : _db = null, _seeds = {};

  CoverSeeds._stored(AppDatabase this._db, this._seeds);

  /// Every stored colour, in one query. The colours of covers that no
  /// podcast has any more (a new cover, a podcast forgotten) go first: the
  /// table does not grow for ever.
  static Future<CoverSeeds> load(AppDatabase db) async {
    await db.customStatement(
      'DELETE FROM cover_colors WHERE artwork_url NOT IN '
      '(SELECT artwork_url FROM podcasts WHERE artwork_url IS NOT NULL)',
    );
    final rows = await db.select(db.coverColors).get();
    return CoverSeeds._stored(db, {
      for (final row in rows) row.artworkUrl: row.seed,
    });
  }

  final AppDatabase? _db;
  final Map<String, int> _seeds;

  /// The colour of the cover at [artworkUrl], when read before.
  int? operator [](Uri artworkUrl) => _seeds[artworkUrl.toString()];

  /// Keeps the colour of the cover at [artworkUrl].
  Future<void> save(Uri artworkUrl, int seed) async {
    _seeds[artworkUrl.toString()] = seed;
    final db = _db;
    if (db == null) return;
    await db
        .into(db.coverColors)
        .insertOnConflictUpdate(
          CoverColorsCompanion.insert(
            artworkUrl: artworkUrl.toString(),
            seed: seed,
          ),
        );
  }
}
