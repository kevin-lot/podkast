// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'podcast_colors.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// A colour scheme from a podcast's look, for the app's [brightness]
/// (readable on the app's surfaces), its dominant colour kept close
/// (`fidelity`): from the cover at [artworkUrl], read at 48 px; without one,
/// or when it can't be read, from the colour its title tile is drawn in
/// ([TitleArtwork.colorOf]). Kept for the session: computed once.

@ProviderFor(coverColors)
final coverColorsProvider = CoverColorsFamily._();

/// A colour scheme from a podcast's look, for the app's [brightness]
/// (readable on the app's surfaces), its dominant colour kept close
/// (`fidelity`): from the cover at [artworkUrl], read at 48 px; without one,
/// or when it can't be read, from the colour its title tile is drawn in
/// ([TitleArtwork.colorOf]). Kept for the session: computed once.

final class CoverColorsProvider
    extends
        $FunctionalProvider<
          AsyncValue<ColorScheme>,
          ColorScheme,
          FutureOr<ColorScheme>
        >
    with $FutureModifier<ColorScheme>, $FutureProvider<ColorScheme> {
  /// A colour scheme from a podcast's look, for the app's [brightness]
  /// (readable on the app's surfaces), its dominant colour kept close
  /// (`fidelity`): from the cover at [artworkUrl], read at 48 px; without one,
  /// or when it can't be read, from the colour its title tile is drawn in
  /// ([TitleArtwork.colorOf]). Kept for the session: computed once.
  CoverColorsProvider._({
    required CoverColorsFamily super.from,
    required (Uri?, String, Brightness) super.argument,
  }) : super(
         retry: null,
         name: r'coverColorsProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$coverColorsHash();

  @override
  String toString() {
    return r'coverColorsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<ColorScheme> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ColorScheme> create(Ref ref) {
    final argument = this.argument as (Uri?, String, Brightness);
    return coverColors(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is CoverColorsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$coverColorsHash() => r'57b91a2bfee4d7b50a85693cd791bdce8916bde3';

/// A colour scheme from a podcast's look, for the app's [brightness]
/// (readable on the app's surfaces), its dominant colour kept close
/// (`fidelity`): from the cover at [artworkUrl], read at 48 px; without one,
/// or when it can't be read, from the colour its title tile is drawn in
/// ([TitleArtwork.colorOf]). Kept for the session: computed once.

final class CoverColorsFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<ColorScheme>,
          (Uri?, String, Brightness)
        > {
  CoverColorsFamily._()
    : super(
        retry: null,
        name: r'coverColorsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// A colour scheme from a podcast's look, for the app's [brightness]
  /// (readable on the app's surfaces), its dominant colour kept close
  /// (`fidelity`): from the cover at [artworkUrl], read at 48 px; without one,
  /// or when it can't be read, from the colour its title tile is drawn in
  /// ([TitleArtwork.colorOf]). Kept for the session: computed once.

  CoverColorsProvider call(
    Uri? artworkUrl,
    String title,
    Brightness brightness,
  ) => CoverColorsProvider._(
    argument: (artworkUrl, title, brightness),
    from: this,
  );

  @override
  String toString() => r'coverColorsProvider';
}
