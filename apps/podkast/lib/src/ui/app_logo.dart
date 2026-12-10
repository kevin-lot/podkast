import 'package:material_ui/material_ui.dart';

/// The Podkast icon, as on the launcher (sources in `assets/icon/`).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 32});

  static const asset = 'assets/icon/podkast.png';

  /// The middle of the gradient of `podkast.svg`: under the icon, its edge
  /// blends in. A test checks it against the SVG.
  static const color = Color(0xFF5E35B1);

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      // Keep the layout if the asset is ever missing.
      errorBuilder: (_, _, _) => Icon(
        Icons.podcasts,
        color: Theme.of(context).colorScheme.primary,
        size: size,
      ),
      filterQuality: FilterQuality.medium,
      height: size,
      semanticLabel: 'Podkast',
      width: size,
    );
  }
}
