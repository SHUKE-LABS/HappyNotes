import 'package:flutter/material.dart';

typedef GalleryImageBuilder = Widget Function(
  BuildContext context,
  String source,
  int index,
);

/// Displays a note's standalone images in the compact layouts used by
/// Mastodon-style timelines.
class ImageGallery extends StatelessWidget {
  static const _gap = 2.0;
  static const _cornerRadius = 8.0;

  final List<String> sources;
  final GalleryImageBuilder imageBuilder;

  const ImageGallery({
    super.key,
    required this.sources,
    required this.imageBuilder,
  });

  @override
  Widget build(BuildContext context) {
    if (sources.isEmpty) {
      return const SizedBox.shrink();
    }
    if (sources.length == 1) {
      return imageBuilder(context, sources.first, 0);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        switch (sources.length) {
          case 2:
            return _twoImageLayout(context);
          case 3:
            return _threeImageLayout(context);
          case 4:
            return _fourImageLayout(context);
          default:
            return _multiImageLayout(context, constraints.maxWidth);
        }
      },
    );
  }

  Widget _twoImageLayout(BuildContext context) {
    return AspectRatio(
      aspectRatio: 2,
      child: Row(
        children: [
          Expanded(child: _tile(context, 0)),
          const SizedBox(width: _gap),
          Expanded(child: _tile(context, 1)),
        ],
      ),
    );
  }

  Widget _threeImageLayout(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.5,
      child: Row(
        children: [
          Expanded(flex: 2, child: _tile(context, 0)),
          const SizedBox(width: _gap),
          Expanded(
            child: Column(
              children: [
                Expanded(child: _tile(context, 1)),
                const SizedBox(height: _gap),
                Expanded(child: _tile(context, 2)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fourImageLayout(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: _tile(context, 0)),
                const SizedBox(width: _gap),
                Expanded(child: _tile(context, 1)),
              ],
            ),
          ),
          const SizedBox(height: _gap),
          Expanded(
            child: Row(
              children: [
                Expanded(child: _tile(context, 2)),
                const SizedBox(width: _gap),
                Expanded(child: _tile(context, 3)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _multiImageLayout(BuildContext context, double maxWidth) {
    final width =
        maxWidth.isFinite ? maxWidth : MediaQuery.sizeOf(context).width;
    final tileWidth = (width - (_gap * 2)) / 3;

    return SizedBox(
      width: width,
      child: Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          for (var index = 0; index < sources.length; index++)
            SizedBox(
              width: tileWidth,
              height: tileWidth,
              child: _tile(context, index),
            ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, int index) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(_cornerRadius),
      child: SizedBox.expand(
        child: imageBuilder(context, sources[index], index),
      ),
    );
  }
}
