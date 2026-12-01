/// How each podcast plays, its speed and its gain boost: see
/// [PodcastSoundStore].
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../library/settings.dart';

/// The boosts offered, in dB: off, then louder and louder (and the more,
/// the more a loud passage may distort).
const boostLevels = [0, 5, 10, 15];

/// How one podcast plays.
@immutable
class PodcastSound {
  const PodcastSound({this.speed = 1.0, this.boostDb = 0});

  final double speed;

  /// Gain added to quiet podcasts, in dB; 0: none.
  final int boostDb;

  bool get isDefault => speed == 1.0 && boostDb == 0;

  PodcastSound copyWith({double? speed, int? boostDb}) => PodcastSound(
    speed: speed ?? this.speed,
    boostDb: boostDb ?? this.boostDb,
  );

  Map<String, Object> toJson() => {'boostDb': boostDb, 'speed': speed};

  factory PodcastSound.fromJson(Map<String, Object?> json) => PodcastSound(
    speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
    boostDb: (json['boostDb'] as num?)?.toInt() ?? 0,
  );

  @override
  bool operator ==(Object other) =>
      other is PodcastSound && other.speed == speed && other.boostDb == boostDb;

  @override
  int get hashCode => Object.hash(speed, boostDb);
}

/// The speed and boost of each podcast, by feed URL, kept across runs: the
/// player applies them to each episode it loads, and changing either while
/// a podcast plays keeps it for that podcast. Podcasts never changed play
/// at 1×, without boost.
class PodcastSoundStore extends ChangeNotifier {
  PodcastSoundStore(this._settings);

  static const _key = 'playback.perPodcast';

  final Settings _settings;
  final _byFeed = <Uri, PodcastSound>{};

  /// Loads the saved choices. Call once at startup.
  Future<void> load() async {
    final saved = await _settings.getString(_key);
    if (saved == null) return;
    try {
      final json = jsonDecode(saved) as Map<String, Object?>;
      _byFeed
        ..clear()
        ..addAll({
          for (final MapEntry(:key, :value) in json.entries)
            Uri.parse(key): PodcastSound.fromJson(
              value! as Map<String, Object?>,
            ),
        });
    } on FormatException catch (e) {
      debugPrint('Podcast sounds unreadable, reset: $e');
    }
    notifyListeners();
  }

  PodcastSound of(Uri feedUrl) => _byFeed[feedUrl] ?? const PodcastSound();

  Future<void> setSpeed(Uri feedUrl, double speed) =>
      _set(feedUrl, of(feedUrl).copyWith(speed: speed));

  Future<void> setBoost(Uri feedUrl, int boostDb) =>
      _set(feedUrl, of(feedUrl).copyWith(boostDb: boostDb));

  Future<void> _set(Uri feedUrl, PodcastSound sound) async {
    if (of(feedUrl) == sound) return;
    // Back to the defaults: nothing to keep.
    _byFeed.remove(feedUrl);
    if (!sound.isDefault) _byFeed[feedUrl] = sound;
    notifyListeners();
    await _settings.setString(
      _key,
      jsonEncode({
        for (final MapEntry(:key, :value) in _byFeed.entries)
          key.toString(): value.toJson(),
      }),
    );
  }
}
