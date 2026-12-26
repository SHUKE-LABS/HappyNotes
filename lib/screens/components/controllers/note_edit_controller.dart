import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../services/clipboard_service.dart';
import '../../../services/image_service.dart';
import '../../../models/note_model.dart';
import '../../../utils/util.dart';
import '../../../services/entitlement_gate.dart';
import '../../../entities/note.dart';
import '../image_warning_dialog.dart';
import 'html_to_markdown_converter.dart';
import '../../../l10n/localizations.dart';

class NoteEditController {
  final ImageService imageService;
  final ClipboardService clipboardService;
  final HtmlToMarkdownConverter htmlToMarkdownConverter;
  TextEditingController textController = TextEditingController();

  NoteModel? _noteModel;
  bool _disposed = false;

  NoteEditController({
    required this.imageService,
    required this.clipboardService,
    required this.htmlToMarkdownConverter,
  });

  void _syncControllerFromModel() {
    if (_disposed) return;
    final noteModel = _noteModel;
    if (noteModel == null) return;
    if (noteModel.content != textController.text) {
      textController.text = noteModel.content;
    }
  }

  void initialize(NoteModel noteModel, Note? note, BuildContext context) {
    assert(_noteModel == null,
        'NoteEditController.initialize() must not be called more than once');
    // Delay the update to avoid triggering a rebuild during the build phase
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;

      if (noteModel.initialContent.isNotEmpty && note == null) {
        noteModel.content = noteModel.initialContent;
      } else if (note != null) {
        noteModel.content = note.content;
      }

      // Set the initial text in the controller
      textController.text = noteModel.content;

      _noteModel = noteModel;
      noteModel.addListener(_syncControllerFromModel);

      // Request focus
      noteModel.requestFocus();
    });
  }

  Future<bool> shouldShowWarning() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool('hideImageWarning') ?? false);
  }

  Future<bool> showWarningDialog(BuildContext context) async {
    if (!await shouldShowWarning()) {
      return true;
    }

    if (!context.mounted) return false;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => const ImageWarningDialog(),
    );

    return result ?? false;
  }

  Future<void> pickAndUploadImage(
      BuildContext context, NoteModel noteModel) async {
    final scaffoldMessengerState = ScaffoldMessenger.of(context);
    final l10n = context.l10n;

    // Show warning dialog first
    final proceed = await showWarningDialog(context);
    if (!proceed) return;

    MultipartFile? imageFile = await imageService.pickImage();

    if (imageFile != null) {
      noteModel.setUploading(true);
      try {
        await imageService.uploadImage(
          imageFile,
          (text) {
            noteModel.setUploading(false);
            noteModel.content += noteModel.content.isEmpty ? text : '\n\n$text';
          },
          (error) {
            noteModel.setUploading(false);
            Util.showError(
              scaffoldMessengerState,
              _localizeImageError(l10n, error),
            );
          },
          localizations: l10n,
        );
      } catch (error) {
        noteModel.setUploading(false);
        if (!context.mounted) return;
        if (!await EntitlementGate.present(context, error)) {
          Util.showError(scaffoldMessengerState, error.toString());
        }
      }
    }
  }

  final _urlPattern = RegExp(r'^https?://[^\s<>]+$', caseSensitive: false);
  final _imageUrlPattern = RegExp(
    r'https?://[^\s<>]+\.(png|jpg|jpeg|gif|webp|bmp)(\?.*)?$',
    caseSensitive: false,
  );

  Future<void> pasteFromClipboard(BuildContext context, NoteModel noteModel) =>
      _paste(context, noteModel, clipboardService.readClipboardContent);

  /// Pastes [content] that the platform has already handed over.
  Future<void> pasteContent(BuildContext context, NoteModel noteModel,
          ClipboardContent content) =>
      _paste(context, noteModel, () async => content);

  Future<void> _paste(BuildContext context, NoteModel noteModel,
      Future<ClipboardContent> Function() readContent) async {
    if (noteModel.isPasting) return;
    final scaffoldMessengerState = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      noteModel.setPasting(true);
      final clipboardContent = await readContent();

      if (clipboardContent.imageBytes != null) {
        await imageService.uploadClipboardImage(
          clipboardContent.imageBytes!,
          (text) => insertTextAtCursor(noteModel, text),
          (error) => Util.showError(
            scaffoldMessengerState,
            _localizeImageError(l10n, error),
          ),
          localizations: l10n,
        );
        return;
      }

      final richText = buildRichPasteContent(
        clipboardContent: clipboardContent,
        isMarkdown: noteModel.isMarkdown,
      );

      if (richText != null) {
        insertTextAtCursor(noteModel, richText);
        return;
      }

      final plainText = buildTextPasteContent(
        clipboardContent: clipboardContent,
        isMarkdown: noteModel.isMarkdown,
      );
      if (plainText != null) {
        insertTextAtCursor(noteModel, plainText);
        return;
      }

      if (clipboardContent.unavailableMessage != null) {
        Util.showError(
          scaffoldMessengerState,
          _localizeClipboardMessage(l10n, clipboardContent),
        );
        return;
      }

      if (clipboardContent.unavailableReason != null) {
        Util.showError(
          scaffoldMessengerState,
          _localizeClipboardMessage(l10n, clipboardContent),
        );
        return;
      }

      Util.showError(
        scaffoldMessengerState,
        l10n.noValidClipboardContent,
      );
    } catch (error) {
      if (!context.mounted) return;
      if (!await EntitlementGate.present(context, error)) {
        Util.showError(scaffoldMessengerState, error.toString());
      }
    } finally {
      noteModel.setPasting(false);
    }
  }

  @visibleForTesting
  String? buildRichPasteContent({
    required ClipboardContent clipboardContent,
    required bool isMarkdown,
  }) {
    if (!isMarkdown) {
      return null;
    }

    return htmlToMarkdownConverter.tryConvert(clipboardContent.html);
  }

  @visibleForTesting
  String? buildTextPasteContent({
    required ClipboardContent clipboardContent,
    required bool isMarkdown,
  }) {
    final text = clipboardContent.text?.trim();
    if (text == null || text.isEmpty) {
      return null;
    }

    return isMarkdown && _urlPattern.hasMatch(text) ? _processUrl(text) : text;
  }

  @visibleForTesting
  void insertTextAtCursor(NoteModel noteModel, String text) {
    final cursorPosition = textController.selection.baseOffset;
    final insertionOffset =
        cursorPosition >= 0 ? cursorPosition : noteModel.content.length;
    final updatedContent = noteModel.content.substring(0, insertionOffset) +
        text +
        noteModel.content.substring(insertionOffset);

    textController.value = TextEditingValue(
      text: updatedContent,
      selection: TextSelection.collapsed(offset: insertionOffset + text.length),
    );
    noteModel.content = updatedContent;
  }

  String _processUrl(String url) {
    return _imageUrlPattern.hasMatch(url) ? '![image]($url)' : '<$url>';
  }

  String _localizeClipboardMessage(
    AppLocalizations l10n,
    ClipboardContent clipboardContent,
  ) {
    switch (clipboardContent.unavailableReason) {
      case ClipboardUnavailableReason.browserContext:
        return l10n.clipboardUnavailableBrowser;
      case ClipboardUnavailableReason.platform:
        return l10n.clipboardUnavailablePlatform;
      case null:
        break;
    }

    switch (clipboardContent.unavailableMessage) {
      case 'Direct clipboard access is unavailable in this browser context. Try Ctrl+V, or use HTTPS/localhost.':
        return l10n.clipboardUnavailableBrowser;
      case 'Clipboard access is not available on this platform.':
        return l10n.clipboardUnavailablePlatform;
      default:
        return clipboardContent.unavailableMessage ??
            l10n.noValidClipboardContent;
    }
  }

  String _localizeImageError(AppLocalizations l10n, String error) {
    if (error == 'Failed to process image from clipboard.') {
      return l10n.failedToProcessClipboardImage;
    }
    return error;
  }

  void dispose() {
    _disposed = true;
    _noteModel?.removeListener(_syncControllerFromModel);
    _noteModel = null;
    textController.dispose();
  }
}
