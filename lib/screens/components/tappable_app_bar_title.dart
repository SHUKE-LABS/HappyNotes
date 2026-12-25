import 'package:flutter/material.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

class TappableAppBarTitle extends StatelessWidget {
  final String title;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const TappableAppBarTitle({
    super.key,
    required this.title,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Row(
        mainAxisSize: MainAxisSize.min, // Prevent Row from expanding
        children: [
          Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: happyColors(context).accentSoft,
              borderRadius: HappyTheme.pillRadius,
            ),
            child: Icon(
              Icons.touch_app,
              size: 16,
              color: happyColors(context).accent,
            ),
          ),
        ],
      ),
    );
  }
}
