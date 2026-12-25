import 'package:flutter/material.dart';

import '../../entities/note.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';
import '../../utils/note_preview.dart';
import 'markdown/web_image_stub.dart' if (dart.library.html) 'markdown/web_image_impl.dart';

/// Up to three lines of a note, with its first image at the right.
class MemoryListItem extends StatelessWidget {
  final Note note;

  const MemoryListItem({Key? key, required this.note}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final preview = notePreview(note.content, isMarkdown: note.isMarkdown);
    final imageUrl = preview.imageUrl;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: preview.text.isEmpty
              ? const SizedBox.shrink()
              : Text(
                  preview.text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: happyColors(context).ink),
                ),
        ),
        if (imageUrl != null) MemoryThumbnail(key: ValueKey(imageUrl), source: imageUrl),
      ],
    );
  }
}

/// A small image which takes no space when it cannot be loaded.
///
/// Use the source as the key: the image is built once for each state.
class MemoryThumbnail extends StatefulWidget {
  final String source;

  const MemoryThumbnail({Key? key, required this.source}) : super(key: key);

  @override
  State<MemoryThumbnail> createState() => _MemoryThumbnailState();
}

class _MemoryThumbnailState extends State<MemoryThumbnail> {
  static const double _size = 60;

  /// On web each new image widget loads the image again, so keep this one.
  late final Widget _image = createWebImage(
    widget.source,
    null,
    null,
    isGalleryTile: true,
    onError: _onError,
  );
  bool _failed = false;

  void _onError() {
    if (mounted && !_failed) setState(() => _failed = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: IgnorePointer(
        child: ClipRRect(
          borderRadius: HappyTheme.smallRadius,
          child: SizedBox.square(dimension: _size, child: _image),
        ),
      ),
    );
  }
}
