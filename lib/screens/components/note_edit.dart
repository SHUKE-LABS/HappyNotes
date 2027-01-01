// NoteEdit.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../dependency_injection.dart';
import '../../entities/note.dart';
import '../../models/note_model.dart';
import '../../services/clipboard_service.dart';
import '../../services/image_service.dart';
import '../../services/note_tag_service.dart';
import '../../services/seq_logger.dart';
import '../../utils/happy_notes_prompts.dart';
import 'controllers/note_edit_controller.dart';
import 'controllers/tag_controller.dart';
import 'controllers/html_to_markdown_converter.dart';
import 'markdown_toolbar.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

class NoteEdit extends StatefulWidget {
  final Note? note;
  final VoidCallback? onSubmit;
  final bool isSaving;

  const NoteEdit({
    Key? key,
    this.note,
    this.onSubmit,
    this.isSaving = false,
  }) : super(key: key);

  @override
  NoteEditState createState() => NoteEditState();
}

class NoteEditState extends State<NoteEdit> {
  late NoteEditController noteEditController;
  late TagController tagController;
  final UndoHistoryController _undoController = UndoHistoryController();

  /// Whether iOS left the system paste button blank. This editor then shows the
  /// app's own button; the next one tries the system button again.
  bool _systemPasteNotDrawn = false;
  String? _editorHint;
  bool? _editorHintPrivacy;

  @override
  void initState() {
    super.initState();
    final clipboardService = locator<ClipboardService>();
    final htmlToMarkdownConverter = locator<HtmlToMarkdownConverter>();
    final imageService = locator<ImageService>();
    final noteTagService = locator<NoteTagService>();
    noteEditController = NoteEditController(
      imageService: imageService,
      clipboardService: clipboardService,
      htmlToMarkdownConverter: htmlToMarkdownConverter,
    );
    tagController = TagController(
        noteTagService: noteTagService, noteEditController: noteEditController);
    final noteModel = context.read<NoteModel>();
    noteEditController.initialize(noteModel, widget.note, context);
  }

  @override
  void dispose() {
    _undoController.dispose();
    noteEditController.dispose();
    tagController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<NoteModel>(builder: (context, noteModel, child) {
      final screenWidth = MediaQuery.of(context).size.width;
      final isSmallScreen = screenWidth < 400;
      final isMobile = defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS;

      final toolbar = MarkdownToolbar(
        textController: noteEditController.textController,
        undoController: _undoController,
        focusNode: noteModel.focusNode,
        onChanged: (text) {
          noteModel.content = text;
        },
        isMarkdown: noteModel.isMarkdown,
        onToggleMarkdown: () => noteModel.toggleMarkdown(),
        onTagPressed: () => tagController.showTagList(
          noteModel,
          noteEditController.textController.text,
          noteEditController.textController.selection.baseOffset,
          context,
        ),
        onImageUpload: () =>
            noteEditController.pickAndUploadImage(context, noteModel),
        onPaste: () async =>
            await noteEditController.pasteFromClipboard(context, noteModel),
        onSystemPaste:
            noteEditController.clipboardService.hasSystemPasteControl &&
                    !_systemPasteNotDrawn
                ? (content) =>
                    noteEditController.pasteContent(context, noteModel, content)
                : null,
        onSystemPasteNotDrawn: (state) {
          SeqLogger.warning('iOS did not draw the paste control: $state');
          setState(() => _systemPasteNotDrawn = true);
        },
        isUploading: noteModel.isUploading,
        isPasting: noteModel.isPasting,
        isSmallScreen: isSmallScreen,
        isPrivate: noteModel.isPrivate,
        onTogglePrivate: () => noteModel.togglePrivate(),
        onSave: widget.onSubmit,
        isSaving: widget.isSaving,
      );

      final editor = Expanded(
        child: _buildEditor(noteModel),
      );

      final children = isMobile ? [editor, toolbar] : [toolbar, editor];
      return Column(children: children);
    });
  }

  Future<void> _handlePaste() async {
    final noteModel = context.read<NoteModel>();
    await noteEditController.pasteFromClipboard(context, noteModel);
  }

  Widget _buildEditor(NoteModel noteModel) {
    final colors = happyColors(context);
    final focusedBorderColor =
        noteModel.isPrivate ? colors.privateAccent : colors.accent;
    final backgroundColor =
        noteModel.isPrivate ? colors.privateSoft : colors.surface;
    final editorHint = _getEditorHint(noteModel.isPrivate, context.l10n);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
          if (widget.onSubmit != null) {
            widget.onSubmit!();
          }
        },
        // Ctrl+V / Cmd+V for rich paste
        SingleActivator(
          LogicalKeyboardKey.keyV,
          control: defaultTargetPlatform != TargetPlatform.macOS,
          meta: defaultTargetPlatform == TargetPlatform.macOS,
        ): _handlePaste,
      },
      child: Listener(
        onPointerDown: (event) {
          tagController.closeOverlay();
        },
        child: AnimatedBuilder(
          animation: noteModel.focusNode,
          builder: (context, child) {
            final hasFocus = noteModel.focusNode.hasFocus;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: backgroundColor,
                border: hasFocus
                    ? Border.all(color: focusedBorderColor, width: 2.0)
                    : Border(bottom: BorderSide(color: colors.line)),
              ),
              child: TextField(
                key: const ValueKey<String>('e2e-note-editor'),
                controller: noteEditController.textController,
                undoController: _undoController,
                focusNode: noteModel.focusNode,
                keyboardType: TextInputType.multiline,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                expands: true,
                enableInteractiveSelection: true,
                stylusHandwritingEnabled: true,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: colors.ink,
                    ),
                decoration: InputDecoration(
                  hintText: editorHint,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 2.0, vertical: 14.0),
                ),
                onChanged: (text) {
                  noteModel.content = text;
                  tagController.handleTextChanged(
                      text,
                      noteEditController.textController.selection,
                      noteModel,
                      context);
                },
              ),
            );
          },
        ),
      ),
    );
  }

  String _getEditorHint(bool isPrivate, AppLocalizations l10n) {
    if (_editorHint == null || _editorHintPrivacy != isPrivate) {
      _editorHint = HappyNotesPrompts.getRandom(isPrivate, l10n);
      _editorHintPrivacy = isPrivate;
    }
    return _editorHint!;
  }
}
