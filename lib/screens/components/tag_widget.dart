import 'package:flutter/material.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

class TagWidget extends StatelessWidget {
  final String tag;
  final VoidCallback? onTap;

  const TagWidget({
    Key? key,
    required this.tag,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: happyColors(context).accentSoft,
            borderRadius: HappyTheme.pillRadius,
          ),
          child: Text(
            tag,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: happyColors(context).accent,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ),
    );
  }
}
