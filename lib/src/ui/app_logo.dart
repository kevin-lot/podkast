import 'package:material_ui/material_ui.dart';

/// The Podkast icon, as on the launcher (sources in `assets/icon/`).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 32});

  static const asset = 'assets/icon/podkast.png';

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      width: size,
      height: size,
      semanticLabel: 'Podkast',
      filterQuality: FilterQuality.medium,
      // Keep the layout if the asset is ever missing.
      errorBuilder: (_, _, _) => Icon(
        Icons.podcasts,
        size: size,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}
