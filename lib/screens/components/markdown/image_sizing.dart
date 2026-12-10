import 'dart:math' as math;

double loneImageHeight(double width, double? aspectRatio) {
  final safeWidth = width.isFinite && width > 0 ? width : 1.0;
  final maxHeight = math.min(400.0, safeWidth * 4 / 3);
  final naturalHeight = aspectRatio == null
      ? math.min(maxHeight, 200.0)
      : safeWidth / aspectRatio;
  return math.min(naturalHeight, maxHeight);
}
