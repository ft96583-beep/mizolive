import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../data/app_config.dart';

/// The Mizo Live app logo, everywhere (Batch 2, system 1).
///
/// The logo comes from the admin panel: [AppConfig.logoUrl]
/// (GET /config -> `logo_url`). When the admin changes the logo,
/// every [AppLogo] in the app shows the new one automatically —
/// splash, login, home header, profile. When the URL is empty,
/// the download fails, or the device is offline, the bundled
/// `assets/logo.png` is shown instead — the brand is never a
/// broken image. No logo is hard-coded anywhere else.
///
/// Batch 3: the admin can also set an SVG logo — it renders with
/// flutter_svg, with the bundled asset as the placeholder/fallback.
class AppLogo extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;
  final BoxFit fit;
  const AppLogo({super.key, required this.width, required this.height, this.borderRadius = 0, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final url = AppConfig.logoUrl.trim();
    final Widget image;
    if (url.isEmpty) {
      image = Image.asset('assets/logo.png', width: width, height: height, fit: fit);
    } else if (url.toLowerCase().split('?').first.endsWith('.svg')) {
      image = SvgPicture.network(
        url,
        width: width,
        height: height,
        fit: fit,
        placeholderBuilder: (_) => Image.asset('assets/logo.png', width: width, height: height, fit: fit),
      );
    } else {
      image = Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => Image.asset('assets/logo.png', width: width, height: height, fit: fit),
      );
    }
    if (borderRadius <= 0) return image;
    return ClipRRect(borderRadius: BorderRadius.circular(borderRadius), child: image);
  }
}
