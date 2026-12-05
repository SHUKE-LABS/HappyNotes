import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/happy_colors.dart';

enum SparrowPose { idle, chirping, happy }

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

    return ExcludeSemantics(
      child: SvgPicture.asset(
        _assetPath,
        width: size,
        height: size * 5 / 6,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        theme: SvgTheme(currentColor: colors.ink),
        colorMapper: _SparrowColorMapper(colors),
      ),
    );
  }
}

@immutable
class _SparrowColorMapper extends ColorMapper {
  const _SparrowColorMapper(this.colors);

  final HappyColors colors;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    return switch (color.toARGB32()) {
      0xFFFFFFFF => colors.surface,
      0xFFFF7A45 => colors.accent,
      _ => color,
    };
  }
}
