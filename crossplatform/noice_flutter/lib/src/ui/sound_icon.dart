import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../models/library_manifest.dart';

/// Renders the manifest's inline SVG icon, tinted to match the theme.
class SoundIcon extends StatelessWidget {
  const SoundIcon({super.key, required this.sound, this.size = 26, this.color});

  final SoundInfo sound;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    if (sound.iconSvg.isEmpty) {
      return Icon(Icons.graphic_eq_rounded, size: size, color: tint);
    }

    return SvgPicture.string(
      sound.iconSvg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
      errorBuilder: (context, error, stackTrace) =>
          Icon(Icons.graphic_eq_rounded, size: size, color: tint),
    );
  }
}
