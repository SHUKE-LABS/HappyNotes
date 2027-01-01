import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:math' as math;
import '../../dependency_injection.dart';
import '../../services/note_tag_service.dart';
import '../../models/note_model.dart';
import '../../utils/util.dart';
import './tag_cloud.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

class TagListOverlay extends StatefulWidget {
  final NoteModel noteModel;
  final String text;
  final int cursorPosition;
  final Function(String, int, String) onTagSelected;

  const TagListOverlay({
    Key? key,
    required this.noteModel,
    required this.text,
    required this.cursorPosition,
    required this.onTagSelected,
  }) : super(key: key);

  @override
  TagListOverlayState createState() => TagListOverlayState();
}

class TagListOverlayState extends State<TagListOverlay> {
  late NoteTagService noteTagService;
  OverlayEntry? _tagListOverlay;
  Timer? _tagListTimer;
  Map<String, int> tagsToShow = {};
  static const int _maxTagsToShow = 25;
  static const double _overlayMargin = 10.0;
  static const double _overlayElevation = 8.0;

  @override
  void initState() {
    super.initState();
    noteTagService = locator<NoteTagService>();
    _fetchTags();
  }

  @override
  void dispose() {
    _tagListTimer?.cancel();
    _tagListOverlay?.remove();
    super.dispose();
  }

  void _fetchTags() async {
    try {
      final tagCloud = await noteTagService.getMyTagCloud();
      final tags = Map<String, int>.fromEntries(tagCloud
          .take(_maxTagsToShow)
          .map((item) => MapEntry(item.tag, item.count)));
      setState(() {
        tagsToShow = tags;
      });
      if (tags.isNotEmpty) {
        _createAndShowTagListOverlay();
      }
    } catch (e) {
      if (mounted) {
        Util.showError(ScaffoldMessenger.of(context),
            context.l10n.failedToLoadTagSuggestions);
      }
    }
  }

  void _createAndShowTagListOverlay() {
    Future.microtask(() {
      if (!mounted) return;

      _tagListOverlay = OverlayEntry(builder: _buildTagList);

      if (mounted) {
        Overlay.of(context).insert(_tagListOverlay!);
      }
    });
  }

  /// Centres the tags in the space above the keyboard. The box grows with its
  /// tags; when they need more than most of that space, it scrolls.
  Widget _buildTagList(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + _overlayMargin;
    final bottom = media.viewInsets.bottom + _overlayMargin;
    final maxHeight = math.max(0.0, media.size.height - top - bottom) * 0.8;

    return Positioned(
      top: top,
      bottom: bottom,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          width: media.size.width * 0.9,
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Material(
            elevation: _overlayElevation,
            borderRadius: HappyTheme.cardRadius,
            color: happyColors(context).surface,
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(8.0),
              child: TagCloud(
                tagData: tagsToShow,
                onTagTap: (tag) {
                  widget.onTagSelected(
                    widget.text,
                    widget.cursorPosition,
                    tag,
                  );
                  _tagListOverlay?.remove();
                  _tagListOverlay = null;
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
