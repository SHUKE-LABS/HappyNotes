import 'package:flutter/material.dart';
import 'dart:math';
import '../../theme/happy_colors.dart';

class TagCloud extends StatelessWidget {
  final Map<String, int> tagData;
  final void Function(String tag)? onTagTap;

  const TagCloud({super.key, required this.tagData, this.onTagTap});

  @override
  Widget build(BuildContext context) {
    int minCount = tagData.values.reduce(min);
    int maxCount = tagData.values.reduce(max);
    final colors = happyColors(context);

    return Wrap(
      spacing: 8.0,
      runSpacing: 4.0,
      children: tagData.entries.map((entry) {
        final String tag = entry.key;
        final int count = entry.value;

        double fontSize = _calculateFontSize(count, minCount, maxCount);
        return GestureDetector(
          onTap: () {
            if (onTagTap != null) {
              onTagTap!(tag);
            }
          },
          child: Text(
            tag,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: fontSize,
                  color: colors.accent,
                ),
          ),
        );
      }).toList(),
    );
  }

  double _calculateFontSize(int count, int minCount, int maxCount) {
    double minFontSize = 16;
    double maxFontSize = 32;

    if (minCount == maxCount) {
      // If all counts are the same, return the middle font size
      return (minFontSize + maxFontSize) / 2;
    }
    return minFontSize +
        ((count - minCount) / (maxCount - minCount)) *
            (maxFontSize - minFontSize);
  }
}
