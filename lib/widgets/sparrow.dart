import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/happy_colors.dart';

enum SparrowPose { idle, chirping, happy }

const _sparrowMoon = Color(0xFFF4F1EA);
const _sparrowInk = Color(0xFF2A2D3A);

class Sparrow extends StatelessWidget {
  const Sparrow({
    super.key,
    this.pose = SparrowPose.idle,
    this.size = 96,
  });

  final SparrowPose pose;
  final double size;

  String get _assetPath => switch (pose) {
        SparrowPose.idle => 'assets/mascot/sparrow_idle.svg',
        SparrowPose.chirping => 'assets/mascot/sparrow_chirping.svg',
        SparrowPose.happy => 'assets/mascot/sparrow_happy.svg',
      };

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final artwork = SvgPicture.asset(
      _assetPath,
      width: size,
      height: size * 5 / 6,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      theme: SvgTheme(currentColor: isDark ? _sparrowInk : colors.ink),
      colorMapper: _SparrowColorMapper(colors, isDark: isDark),
    );

    return ExcludeSemantics(
      child: isDark
          ? SizedBox(
              width: size * 1.15,
              height: size * 1.15,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: _sparrowMoon,
                  shape: BoxShape.circle,
                ),
                child: Center(child: artwork),
              ),
            )
          : artwork,
    );
  }
}

@immutable
class _SparrowColorMapper extends ColorMapper {
  const _SparrowColorMapper(this.colors, {required this.isDark});

  final HappyColors colors;
  final bool isDark;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    return switch (color.toARGB32()) {
      0xFFFFFFFF => isDark ? _sparrowMoon : colors.surface,
      0xFFFF7A45 => colors.accent,
      _ => color,
    };
  }
}
