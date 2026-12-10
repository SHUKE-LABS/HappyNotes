import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_selectionarea/flutter_markdown.dart';
import 'package:photo_view/photo_view.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:get_it/get_it.dart';
import 'package:flutter/foundation.dart';
import '../../../services/image_service.dart';
import '../../../utils/util.dart';
import '../../../app_config.dart';
import '../../../l10n/localizations.dart';
import '../../../theme/happy_colors.dart';
import '../../../theme/happy_theme.dart';
import 'image_gallery.dart';

// Conditional imports for web
import 'web_image_stub.dart' if (dart.library.html) 'web_image_impl.dart';

class ImageBuilder extends MarkdownElementBuilder {
  final BuildContext parentContext;
  final List<String> imageSources;
  final ImageProvider<Object> Function(String) _imageProviderFactory;
  final GetIt _locator = GetIt.instance;
  int _imageVisitCount = 0;

  ImageBuilder(
    this.parentContext,
    this.imageSources, {
    ImageProvider<Object> Function(String)? imageProviderFactory,
  }) : _imageProviderFactory = imageProviderFactory ?? _networkImage;

  static ImageProvider<Object> _networkImage(String source) =>
      NetworkImage(source);

  @override
  Widget visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    if (element.tag == 'gallery') {
      return _buildGallery(element);
    }

    final src = element.attributes['src'] ?? '';
    final imageIndex = _nextImageIndex();

    return createWebImage(
      src,
      () => _showFullScreenImage(src, imageIndex),
      () => _showSaveImageDialog(src),
    );
  }

  Widget _buildGallery(md.Element element) {
    final sources = [
      for (final child in element.children ?? const <md.Node>[])
        if (child is md.Element && child.tag == 'gallery-image')
          child.attributes['src'] ?? '',
    ];
    final firstImageIndex =
        imageSources.isEmpty ? 0 : _imageVisitCount % imageSources.length;
    _imageVisitCount += sources.length;

    return ImageGallery(
      sources: sources,
      imageBuilder: (_, source, index) {
        final imageIndex = imageSources.isEmpty
            ? 0
            : (firstImageIndex + index) % imageSources.length;

        void onTap() {
          _showFullScreenImage(source, imageIndex);
        }

        void onLongPress() {
          _showSaveImageDialog(source);
        }

        if (sources.length == 1) {
          return createWebImage(
            source,
            onTap,
            onLongPress,
            imageProvider: _imageProviderFactory(source),
            isLoneImage: true,
          );
        }
        return createWebImage(
          source,
          onTap,
          onLongPress,
          isGalleryTile: true,
        );
      },
    );
  }

  int _nextImageIndex() {
    if (imageSources.isEmpty) {
      _imageVisitCount++;
      return 0;
    }
    return _imageVisitCount++ % imageSources.length;
  }

  void _showFullScreenImage(String url, int imageIndex) {
    final sources = imageSources.isEmpty ? [url] : imageSources;
    final safeIndex = imageIndex < 0
        ? 0
        : imageIndex >= sources.length
            ? sources.length - 1
            : imageIndex;

    if (kIsWeb) {
      _showWebFullScreenImage(sources, safeIndex);
    } else {
      _showMobileFullScreenImage(sources, safeIndex);
    }
  }

  void _showMobileFullScreenImage(List<String> urls, int initialIndex) {
    final colors = happyColors(parentContext);

    showDialog<void>(
      context: parentContext,
      barrierDismissible: true,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: colors.ink,
        child: _MobileFullScreenImageViewer(
          urls: urls,
          initialIndex: initialIndex,
          colors: colors,
          onClose: () => Navigator.of(ctx).pop(),
          onSave: _showSaveImageDialog,
        ),
      ),
    );
  }

  void _showWebFullScreenImage(List<String> urls, int initialIndex) {
    final colors = happyColors(parentContext);

    showDialog<void>(
      context: parentContext,
      barrierDismissible: true,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: colors.ink,
        child: _WebFullScreenImageViewer(
          urls: urls,
          initialIndex: initialIndex,
          colors: colors,
          onClose: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }

  void _showSaveImageDialog(String url) {
    // For iOS web (Safari or Chrome), don't show dialog since user is already long-pressing
    if (AppConfig.isIOSWeb) {
      return; // Let the native context menu handle it
    }

    showDialog(
      context: parentContext,
      builder: (ctx) => AlertDialog(
        title: Text(kIsWeb
            ? parentContext.l10n.openImage
            : parentContext.l10n.saveImage),
        content: Text(kIsWeb
            ? parentContext.l10n.openImageQuestion
            : parentContext.l10n.saveImageQuestion),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(parentContext.l10n.cancel),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _saveImage(url);
            },
            child: Text(
                kIsWeb ? parentContext.l10n.open : parentContext.l10n.save),
          ),
        ],
      ),
    );
  }

  Future<void> _saveImage(String url) async {
    final imageService = _locator<ImageService>();
    final result = await imageService.saveImageToGallery(url);

    if (parentContext.mounted) {
      final message = result
          ? (kIsWeb
              ? parentContext.l10n.downloadTriggered
              : parentContext.l10n.imageSaved)
          : (kIsWeb
              ? parentContext.l10n.failedToDownloadImage
              : parentContext.l10n.failedToSaveImage);
      Util.showInfo(ScaffoldMessenger.of(parentContext), message);
    }
  }
}

class _MobileFullScreenImageViewer extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;
  final HappyColors colors;
  final VoidCallback onClose;
  final ValueChanged<String> onSave;

  const _MobileFullScreenImageViewer({
    required this.urls,
    required this.initialIndex,
    required this.colors,
    required this.onClose,
    required this.onSave,
  });

  @override
  State<_MobileFullScreenImageViewer> createState() =>
      _MobileFullScreenImageViewerState();
}

class _MobileFullScreenImageViewerState
    extends State<_MobileFullScreenImageViewer> {
  late final PageController _pageController;
  late final List<PhotoViewController> _photoControllers;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    _photoControllers = [
      for (var i = 0; i < widget.urls.length; i++) PhotoViewController(),
    ];
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (final controller in _photoControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.urls.length || index == _currentIndex) {
      return;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        PhotoViewGestureDetectorScope(
          axis: Axis.horizontal,
          child: PageView.builder(
            controller: _pageController,
            itemCount: widget.urls.length,
            onPageChanged: (index) {
              setState(() => _currentIndex = index);
            },
            itemBuilder: (context, index) {
              return Center(
                child: PhotoView(
                  key: ValueKey(index),
                  imageProvider: NetworkImage(widget.urls[index]),
                  minScale: PhotoViewComputedScale.contained,
                  maxScale: PhotoViewComputedScale.covered * 4,
                  backgroundDecoration: BoxDecoration(color: widget.colors.ink),
                  enableRotation: false,
                  controller: _photoControllers[index],
                  enablePanAlways: false,
                  strictScale: true,
                  tightMode: true,
                  filterQuality: FilterQuality.high,
                  loadingBuilder: (context, event) => Center(
                    child: CircularProgressIndicator(
                      color: widget.colors.surface,
                    ),
                  ),
                  errorBuilder: (context, error, stackTrace) => Center(
                    child: Icon(
                      Icons.error,
                      color: widget.colors.surface,
                      size: 48,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onDoubleTap: () => _photoControllers[_currentIndex].reset(),
            onLongPress: () => widget.onSave(widget.urls[_currentIndex]),
            child: const SizedBox.expand(),
          ),
        ),
        Positioned.fill(
          child: _FullScreenImageControls(
            colors: widget.colors,
            currentIndex: _currentIndex,
            total: widget.urls.length,
            closeButtonUsesSafeArea: true,
            onClose: widget.onClose,
            onPrevious:
                _currentIndex > 0 ? () => _goTo(_currentIndex - 1) : null,
            onNext: _currentIndex < widget.urls.length - 1
                ? () => _goTo(_currentIndex + 1)
                : null,
          ),
        ),
      ],
    );
  }
}

class _WebFullScreenImageViewer extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;
  final HappyColors colors;
  final VoidCallback onClose;

  const _WebFullScreenImageViewer({
    required this.urls,
    required this.initialIndex,
    required this.colors,
    required this.onClose,
  });

  @override
  State<_WebFullScreenImageViewer> createState() =>
      _WebFullScreenImageViewerState();
}

class _WebFullScreenImageViewerState extends State<_WebFullScreenImageViewer> {
  late final PageController _pageController;
  late final FocusNode _focusNode;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    _focusNode = FocusNode(debugLabel: 'full-screen-image-viewer')
      ..onKeyEvent = _handleKeyEvent;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.urls.length || index == _currentIndex) {
      return;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _goTo(_currentIndex - 1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _goTo(_currentIndex + 1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.urls.length,
            onPageChanged: (index) {
              setState(() => _currentIndex = index);
            },
            itemBuilder: (context, index) {
              return Center(
                child: createWebImage(
                  widget.urls[index],
                  () {},
                  () {},
                  isFullScreen: true,
                ),
              );
            },
          ),
          Positioned.fill(
            child: _FullScreenImageControls(
              colors: widget.colors,
              currentIndex: _currentIndex,
              total: widget.urls.length,
              closeButtonUsesSafeArea: false,
              onClose: widget.onClose,
              onPrevious:
                  _currentIndex > 0 ? () => _goTo(_currentIndex - 1) : null,
              onNext: _currentIndex < widget.urls.length - 1
                  ? () => _goTo(_currentIndex + 1)
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenImageControls extends StatelessWidget {
  final HappyColors colors;
  final int currentIndex;
  final int total;
  final bool closeButtonUsesSafeArea;
  final VoidCallback onClose;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const _FullScreenImageControls({
    required this.colors,
    required this.currentIndex,
    required this.total,
    required this.closeButtonUsesSafeArea,
    required this.onClose,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (total > 1)
          Positioned(
            top: 16,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.ink.withValues(alpha: 0.54),
                    borderRadius: HappyTheme.inputRadius,
                  ),
                  child: Text(
                    '${currentIndex + 1} / $total',
                    style: TextStyle(color: colors.surface),
                  ),
                ),
              ),
            ),
          ),
        if (onPrevious != null)
          Positioned(
            left: 16,
            top: 0,
            bottom: 0,
            child: SafeArea(
              child: Center(
                child: _NavigationButton(
                  icon: Icons.chevron_left,
                  tooltip: context.l10n.previousImage,
                  colors: colors,
                  onPressed: onPrevious!,
                ),
              ),
            ),
          ),
        if (onNext != null)
          Positioned(
            right: 16,
            top: 0,
            bottom: 0,
            child: SafeArea(
              child: Center(
                child: _NavigationButton(
                  icon: Icons.chevron_right,
                  tooltip: context.l10n.nextImage,
                  colors: colors,
                  onPressed: onNext!,
                ),
              ),
            ),
          ),
        Positioned(
          top: 16,
          right: 16,
          child: closeButtonUsesSafeArea
              ? SafeArea(child: _buildCloseButton())
              : _buildCloseButton(),
        ),
      ],
    );
  }

  Widget _buildCloseButton() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onClose,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: colors.ink.withValues(alpha: 0.54),
          borderRadius: HappyTheme.inputRadius,
        ),
        child: Icon(Icons.close, color: colors.surface, size: 24),
      ),
    );
  }
}

class _NavigationButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final HappyColors colors;
  final VoidCallback onPressed;

  const _NavigationButton({
    required this.icon,
    required this.tooltip,
    required this.colors,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: colors.ink.withValues(alpha: 0.54),
        borderRadius: HappyTheme.inputRadius,
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: colors.surface, size: 32),
      ),
    );
  }
}
