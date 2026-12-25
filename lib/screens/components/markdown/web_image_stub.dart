import 'package:flutter/material.dart';
import '../../../l10n/localizations.dart';
import '../../../theme/happy_colors.dart';
import 'image_sizing.dart';

// Stub implementation for non-web platforms.
// Only gallery tiles report a failed load through onError.
Widget createWebImage(
  String src,
  VoidCallback? onTap,
  VoidCallback? onLongPress, {
  bool isFullScreen = false,
  bool isGalleryTile = false,
  bool isLoneImage = false,
  ImageProvider<Object>? imageProvider,
  VoidCallback? onError,
}) {
  if (isFullScreen) {
    return Image.network(
      src,
      fit: BoxFit.contain,
    );
  }

  if (isGalleryTile) {
    return _withGestureOverlay(
      Image.network(
        src,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (context, error, stackTrace) {
          if (onError == null) return _failedImage(context, src);
          // This runs during a build, when the caller cannot rebuild.
          WidgetsBinding.instance.addPostFrameCallback((_) => onError());
          return const SizedBox.shrink();
        },
      ),
      onTap,
      onLongPress,
    );
  }

  if (isLoneImage) {
    return _LoneImage(
      key: ValueKey(src),
      src: src,
      provider: imageProvider ?? NetworkImage(src),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  // Keep the existing unconstrained image mode for images that share a line
  // with text or are nested in another Markdown element.
  return Container(
    constraints: const BoxConstraints(
      maxHeight: 300,
      minHeight: 150,
    ),
    child: Stack(
      children: [
        SizedBox(
          width: double.infinity,
          child: Image.network(
            src,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return const Center(child: CircularProgressIndicator());
            },
            errorBuilder: (context, error, stackTrace) =>
                _failedImage(context, src),
          ),
        ),
        if (onTap != null || onLongPress != null)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onTap,
              onLongPress: onLongPress,
              child: const SizedBox(),
            ),
          ),
      ],
    ),
  );
}

Widget _withGestureOverlay(
  Widget child,
  VoidCallback? onTap,
  VoidCallback? onLongPress,
) {
  return Stack(
    fit: StackFit.expand,
    children: [
      child,
      if (onTap != null || onLongPress != null)
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: onTap,
            onLongPress: onLongPress,
            child: const SizedBox.expand(),
          ),
        ),
    ],
  );
}

Widget _failedImage(BuildContext context, String src) {
  return Container(
    padding: const EdgeInsets.all(8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.broken_image, color: happyColors(context).muted),
        const SizedBox(height: 4),
        Text(
          context.l10n.failedToLoadImage,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 12),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          src.length > 40 ? '${src.substring(0, 40)}...' : src,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10),
        ),
      ],
    ),
  );
}

class _LoneImage extends StatefulWidget {
  final String src;
  final ImageProvider<Object> provider;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _LoneImage({
    super.key,
    required this.src,
    required this.provider,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  State<_LoneImage> createState() => _LoneImageState();
}

class _LoneImageState extends State<_LoneImage> {
  late final ImageStreamListener _imageStreamListener;
  ImageStream? _imageStream;
  double? _aspectRatio;

  @override
  void initState() {
    super.initState();
    _imageStreamListener = ImageStreamListener((info, synchronousCall) {
      final image = info.image;
      final aspectRatio = image.width / image.height;
      if (mounted && _aspectRatio != aspectRatio) {
        setState(() => _aspectRatio = aspectRatio);
      }
    });
    _imageStream = widget.provider.resolve(const ImageConfiguration());
    _imageStream!.addListener(_imageStreamListener);
  }

  @override
  void dispose() {
    _imageStream?.removeListener(_imageStreamListener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final height = loneImageHeight(width, _aspectRatio);

        return SizedBox(
          width: double.infinity,
          height: height,
          child: _withGestureOverlay(
            Image(
              image: widget.provider,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return const Center(child: CircularProgressIndicator());
              },
              errorBuilder: (context, error, stackTrace) =>
                  _failedImage(context, widget.src),
            ),
            widget.onTap,
            widget.onLongPress,
          ),
        );
      },
    );
  }
}
