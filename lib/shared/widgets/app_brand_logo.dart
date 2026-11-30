import 'package:material_ui/material_ui.dart';

class AppBrandLogo extends StatelessWidget {
  const AppBrandLogo({super.key, this.size = 220});

  final double size;

  static const assetPath = 'assets/branding/mytmpos-logo-principal.png';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'Logo MyTMPOS',
      child: Image.asset(
        assetPath,
        key: const ValueKey('mytmpos-brand-logo'),
        width: size,
        height: size,
        fit: BoxFit.contain,
      ),
    );
  }
}
