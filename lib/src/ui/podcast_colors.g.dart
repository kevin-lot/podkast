// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'podcast_colors.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The dominant colour (ARGB) of the cover at [artworkUrl], read at 48 px
/// as [ColorScheme.fromImageProvider] does, and kept in the database
/// ([CoverSeeds]): the next starts of the app do not read the cover again.
/// Kept for the session: read once.

@ProviderFor(coverSeed)
final coverSeedProvider = CoverSeedFamily._();

/// The dominant colour (ARGB) of the cover at [artworkUrl], read at 48 px
/// as [ColorScheme.fromImageProvider] does, and kept in the database
/// ([CoverSeeds]): the next starts of the app do not read the cover again.
/// Kept for the session: read once.

final class CoverSeedProvider
    extends $FunctionalProvider<AsyncValue<int>, int, FutureOr<int>>
    with $FutureModifier<int>, $FutureProvider<int> {
  /// The dominant colour (ARGB) of the cover at [artworkUrl], read at 48 px
  /// as [ColorScheme.fromImageProvider] does, and kept in the database
  /// ([CoverSeeds]): the next starts of the app do not read the cover again.
  /// Kept for the session: read once.
  CoverSeedProvider._({
    required CoverSeedFamily super.from,
    required Uri super.argument,
  }) : super(
         retry: null,
         name: r'coverSeedProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$coverSeedHash();

  @override
  String toString() {
    return r'coverSeedProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<int> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<int> create(Ref ref) {
    final argument = this.argument as Uri;
    return coverSeed(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is CoverSeedProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$coverSeedHash() => r'e46eada36fb0d2c3a96c1e35f0685356d01a21af';

/// The dominant colour (ARGB) of the cover at [artworkUrl], read at 48 px
/// as [ColorScheme.fromImageProvider] does, and kept in the database
/// ([CoverSeeds]): the next starts of the app do not read the cover again.
/// Kept for the session: read once.

final class CoverSeedFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<int>, Uri> {
  CoverSeedFamily._()
    : super(
        retry: null,
        name: r'coverSeedProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// The dominant colour (ARGB) of the cover at [artworkUrl], read at 48 px
  /// as [ColorScheme.fromImageProvider] does, and kept in the database
  /// ([CoverSeeds]): the next starts of the app do not read the cover again.
  /// Kept for the session: read once.

  CoverSeedProvider call(Uri artworkUrl) =>
      CoverSeedProvider._(argument: artworkUrl, from: this);

  @override
  String toString() => r'coverSeedProvider';
}

/// A podcast's colour scheme from its [seed] colour, for the app's
/// [brightness] (readable on the app's surfaces), the seed kept close
/// (`fidelity`).

@ProviderFor(seedColors)
final seedColorsProvider = SeedColorsFamily._();

/// A podcast's colour scheme from its [seed] colour, for the app's
/// [brightness] (readable on the app's surfaces), the seed kept close
/// (`fidelity`).

final class SeedColorsProvider
    extends $FunctionalProvider<ColorScheme, ColorScheme, ColorScheme>
    with $Provider<ColorScheme> {
  /// A podcast's colour scheme from its [seed] colour, for the app's
  /// [brightness] (readable on the app's surfaces), the seed kept close
  /// (`fidelity`).
  SeedColorsProvider._({
    required SeedColorsFamily super.from,
    required (int, ui.Brightness) super.argument,
  }) : super(
         retry: null,
         name: r'seedColorsProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$seedColorsHash();

  @override
  String toString() {
    return r'seedColorsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $ProviderElement<ColorScheme> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ColorScheme create(Ref ref) {
    final argument = this.argument as (int, ui.Brightness);
    return seedColors(ref, argument.$1, argument.$2);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ColorScheme value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ColorScheme>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SeedColorsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$seedColorsHash() => r'8944771894e9b6ea896f84d84b430fa15a6ea715';

/// A podcast's colour scheme from its [seed] colour, for the app's
/// [brightness] (readable on the app's surfaces), the seed kept close
/// (`fidelity`).

final class SeedColorsFamily extends $Family
    with $FunctionalFamilyOverride<ColorScheme, (int, ui.Brightness)> {
  SeedColorsFamily._()
    : super(
        retry: null,
        name: r'seedColorsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// A podcast's colour scheme from its [seed] colour, for the app's
  /// [brightness] (readable on the app's surfaces), the seed kept close
  /// (`fidelity`).

  SeedColorsProvider call(int seed, ui.Brightness brightness) =>
      SeedColorsProvider._(argument: (seed, brightness), from: this);

  @override
  String toString() => r'seedColorsProvider';
}
