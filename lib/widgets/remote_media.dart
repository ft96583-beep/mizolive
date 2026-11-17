import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A remote image that can be PNG/JPG or SVG (Batch 3: the admin
/// sets artwork URLs from the panel — gifts, banners, logos).
/// SVG URLs render with flutter_svg; anything else with
/// Image.network. On any failure the fallback icon is shown —
/// the UI is never a broken image or a blank box.
class RemoteMedia extends StatelessWidget {
  final String url;
  final double size;
  final IconData fallbackIcon;
  final double borderRadius;
  const RemoteMedia({super.key, required this.url, this.size = 42, this.fallbackIcon = Icons.image_outlined, this.borderRadius = 12});

  bool get _isSvg => url.trim().toLowerCase().split('?').first.endsWith('.svg');

  Widget _fallback() => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: const Color(0xFFEDF3F1), borderRadius: BorderRadius.circular(borderRadius)),
        child: Icon(fallbackIcon, size: size * 0.5, color: const Color(0xFF8A9894)),
      );

  @override
  Widget build(BuildContext context) {
    if (url.trim().isEmpty) return _fallback();
    if (_isSvg) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: SvgPicture.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.contain,
          placeholderBuilder: (_) => _fallback(),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallback(),
      ),
    );
  }
}
