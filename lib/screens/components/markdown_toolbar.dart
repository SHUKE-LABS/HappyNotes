import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../services/clipboard_service.dart';
import '../../utils/util.dart';
import 'controllers/markdown_format_service.dart';
import 'ios_paste_button.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

/// A unified toolbar for the note editor.
/// In non-markdown mode: shows only M↓ toggle and # tag button.
/// In markdown mode: shows M↓, formatting buttons, upload, paste, and # tag.
class MarkdownToolbar extends StatelessWidget {
  final TextEditingController textController;
  final UndoHistoryController undoController;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final bool isMarkdown;
  final VoidCallback onToggleMarkdown;
  final VoidCallback onTagPressed;
  final VoidCallback? onImageUpload;
  final VoidCallback? onPaste;

  /// Receives content from the system paste button. When set, that button
  /// replaces the one that calls [onPaste].
  final ValueChanged<ClipboardContent>? onSystemPaste;

  /// Receives the measured state if iOS leaves the system paste button blank.
  final ValueChanged<String>? onSystemPasteNotDrawn;
  final bool isUploading;
  final bool isPasting;
  final bool isSmallScreen;
  final bool isPrivate;
  final VoidCallback? onTogglePrivate;
  final VoidCallback? onSave;
  final bool isSaving;

  const MarkdownToolbar({
    Key? key,
    required this.textController,
    required this.undoController,
    required this.focusNode,
    required this.onChanged,
    required this.isMarkdown,
    required this.onToggleMarkdown,
    required this.onTagPressed,
    this.onImageUpload,
    this.onPaste,
    this.onSystemPaste,
    this.onSystemPasteNotDrawn,
    this.isUploading = false,
    this.isPasting = false,
    this.isSmallScreen = false,
    this.isPrivate = true,
    this.onTogglePrivate,
    this.onSave,
    this.isSaving = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = happyColors(context);
    final iconSize = isSmallScreen ? 18.0 : 20.0;
    final padding = isSmallScreen ? 6.0 : 8.0;

    // Wraps an action to refocus the editor after execution
    VoidCallback withRefocus(VoidCallback action) {
      return () {
        action();
        _refocusEditor();
      };
    }

    return Container(
      // The system paste button needs 34.3 points; 41 leaves it 40.
      height: onSystemPaste != null
          ? 41.0
          : isSmallScreen
              ? 36.0
              : 40.0,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: IconTheme(
              data: IconThemeData(color: colors.muted),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  // M↓ toggle — always visible
                  _buildButton(
                    tooltip: l10n.markdownToolbar,
                    child: Text(
                      'M↓',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontSize: isSmallScreen ? 14.0 : 16.0,
                            color: isMarkdown ? colors.accent : colors.muted,
                            fontWeight: isMarkdown
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                    ),
                    onTap: withRefocus(onToggleMarkdown),
                    padding: padding,
                  ),
                  if (!isMarkdown) ...[
                    // Non-markdown mode: only # tag button
                    _buildButton(
                      tooltip: l10n.tag,
                      icon: Icons.tag,
                      iconSize: iconSize,
                      iconColor: colors.muted,
                      onTap: withRefocus(onTagPressed),
                      padding: padding,
                    ),
                  ],
                  if (isMarkdown) ...[
                    _verticalDivider(colors.line),
                    // Tag
                    _buildButton(
                      tooltip: l10n.tag,
                      icon: Icons.tag,
                      iconSize: iconSize,
                      onTap: withRefocus(onTagPressed),
                      padding: padding,
                    ),
                    // Bold
                    _buildButton(
                      tooltip: l10n.bold,
                      icon: Icons.format_bold,
                      iconSize: iconSize,
                      onTap:
                          withRefocus(() => MarkdownFormatService.wrapSelection(
                                textController,
                                prefix: '**',
                                suffix: '**',
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    // Paste
                    if (onSystemPaste != null && !isPasting)
                      IosPasteButton(
                        foregroundColor: colors.muted,
                        backgroundColor: colors.surface,
                        onPaste: (content) {
                          onSystemPaste!(content);
                          _refocusEditor();
                        },
                        onNotDrawn: (state) =>
                            onSystemPasteNotDrawn?.call(state),
                      )
                    else if (onPaste != null && Util.isPasteBoardSupported())
                      _buildButton(
                        tooltip: l10n.paste,
                        icon: Icons.paste,
                        iconSize: iconSize - 2,
                        onTap: withRefocus(onPaste!),
                        padding: padding,
                        isLoading: isPasting,
                      ),
                    // Image upload
                    if (onImageUpload != null &&
                        (kIsWeb ||
                            defaultTargetPlatform != TargetPlatform.macOS))
                      _buildButton(
                        tooltip: l10n.addImage,
                        icon: Icons.add_photo_alternate,
                        iconSize: iconSize - 2,
                        onTap: withRefocus(onImageUpload!),
                        padding: padding,
                        isLoading: isUploading,
                      ),
                    // Link
                    _buildButton(
                      tooltip: l10n.link,
                      icon: Icons.link,
                      iconSize: iconSize,
                      onTap: withRefocus(() => MarkdownFormatService.insertLink(
                            textController,
                            onChanged: onChanged,
                          )),
                      padding: padding,
                    ),
                    // Heading
                    _buildButton(
                      tooltip: l10n.heading,
                      icon: Icons.title,
                      iconSize: iconSize,
                      onTap:
                          withRefocus(() => MarkdownFormatService.cycleHeading(
                                textController,
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    // Inline code (before Code block)
                    _buildButton(
                      tooltip: l10n.inlineCode,
                      icon: Icons.data_object,
                      iconSize: iconSize,
                      onTap:
                          withRefocus(() => MarkdownFormatService.wrapSelection(
                                textController,
                                prefix: '`',
                                suffix: '`',
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    // Code block
                    _buildButton(
                      tooltip: l10n.codeBlock,
                      icon: Icons.code,
                      iconSize: iconSize,
                      onTap: withRefocus(
                          () => MarkdownFormatService.insertCodeBlock(
                                textController,
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    // Quote
                    _buildButton(
                      tooltip: l10n.quote,
                      icon: Icons.format_quote,
                      iconSize: iconSize,
                      onTap: withRefocus(
                          () => MarkdownFormatService.toggleLinePrefix(
                                textController,
                                prefix: '> ',
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    // Horizontal rule
                    _buildButton(
                      tooltip: l10n.horizontalRule,
                      icon: Icons.horizontal_rule,
                      iconSize: iconSize,
                      onTap: withRefocus(
                          () => MarkdownFormatService.insertHorizontalRule(
                                textController,
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    // Italic (before Strikethrough)
                    _buildButton(
                      tooltip: l10n.italic,
                      icon: Icons.format_italic,
                      iconSize: iconSize,
                      onTap:
                          withRefocus(() => MarkdownFormatService.wrapSelection(
                                textController,
                                prefix: '*',
                                suffix: '*',
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    // Strikethrough
                    _buildButton(
                      tooltip: l10n.strikethrough,
                      icon: Icons.format_strikethrough,
                      iconSize: iconSize,
                      onTap:
                          withRefocus(() => MarkdownFormatService.wrapSelection(
                                textController,
                                prefix: '~~',
                                suffix: '~~',
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    // Numbered list
                    _buildButton(
                      tooltip: l10n.numberedList,
                      icon: Icons.format_list_numbered,
                      iconSize: iconSize,
                      onTap: withRefocus(
                          () => MarkdownFormatService.toggleLinePrefix(
                                textController,
                                prefix: '1. ',
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    // Bullet list
                    _buildButton(
                      tooltip: l10n.bulletList,
                      icon: Icons.format_list_bulleted,
                      iconSize: iconSize,
                      onTap: withRefocus(
                          () => MarkdownFormatService.toggleLinePrefix(
                                textController,
                                prefix: '- ',
                                onChanged: onChanged,
                              )),
                      padding: padding,
                    ),
                    _verticalDivider(colors.line),
                    ValueListenableBuilder<UndoHistoryValue>(
                      valueListenable: undoController,
                      builder: (context, value, child) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildButton(
                              tooltip: l10n.undo,
                              icon: Icons.undo,
                              iconSize: iconSize,
                              iconColor: value.canUndo
                                  ? colors.muted
                                  : colors.disabled,
                              enabled: value.canUndo,
                              onTap: () {
                                if (value.canUndo) {
                                  undoController.undo();
                                  _refocusEditor();
                                }
                              },
                              padding: padding,
                            ),
                            _buildButton(
                              tooltip: l10n.redo,
                              icon: Icons.redo,
                              iconSize: iconSize,
                              iconColor: value.canRedo
                                  ? colors.muted
                                  : colors.disabled,
                              enabled: value.canRedo,
                              onTap: () {
                                if (value.canRedo) {
                                  undoController.redo();
                                  _refocusEditor();
                                }
                              },
                              padding: padding,
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          _buildPrivacyButton(context, l10n, colors),
          _buildSaveButton(context, l10n, colors),
        ],
      ),
    );
  }

  /// Re-requests focus on the editor after a toolbar action,
  /// preserving the cursor position set by MarkdownFormatService.
  void _refocusEditor() {
    // Use post-frame callback to ensure focus is requested after the
    // current frame completes (toolbar button's focus handling is done)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!focusNode.hasFocus) {
        focusNode.requestFocus();
      }
    });
  }

  Widget _buildButton({
    required String tooltip,
    required VoidCallback onTap,
    required double padding,
    IconData? icon,
    double? iconSize,
    Color? iconColor,
    Widget? child,
    bool isLoading = false,
    bool enabled = true,
  }) {
    final contentSize = iconSize ?? 20.0;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: isLoading || !enabled ? null : onTap,
        borderRadius: HappyTheme.compactRadius,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: padding),
          child: SizedBox(
            height: double.infinity,
            child: Center(
              child: isLoading
                  ? SizedBox(
                      width: contentSize,
                      height: contentSize,
                      child: const CircularProgressIndicator(strokeWidth: 2.0),
                    )
                  : child ?? Icon(icon, size: contentSize, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }

  Widget _verticalDivider(Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: VerticalDivider(width: 1, thickness: 1, color: color),
    );
  }

  Widget _buildPrivacyButton(
      BuildContext context, AppLocalizations l10n, HappyColors colors) {
    final disabled = isSaving || isUploading || onTogglePrivate == null;
    return Tooltip(
      message: isPrivate ? l10n.private : l10n.public,
      child: InkWell(
        key: const ValueKey<String>('e2e-note-privacy'),
        onTap: disabled
            ? null
            : () {
                onTogglePrivate?.call();
                _refocusEditor();
              },
        borderRadius: HappyTheme.compactRadius,
        child: SizedBox(
          width: isSmallScreen ? 32.0 : 36.0,
          height: double.infinity,
          child: Center(
            child: Icon(
              isPrivate ? Icons.lock : Icons.lock_open,
              size: isSmallScreen ? 18.0 : 20.0,
              color: isPrivate ? colors.privateAccent : colors.muted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSaveButton(
      BuildContext context, AppLocalizations l10n, HappyColors colors) {
    final disabled = isSaving || isUploading || onSave == null;
    final busy = isSaving || isUploading;
    final height = isSmallScreen ? 28.0 : 30.0;
    return Tooltip(
      message: l10n.save,
      child: InkWell(
        key: const ValueKey<String>('e2e-note-save'),
        onTap: disabled ? null : onSave,
        borderRadius: HappyTheme.pillRadius,
        child: Container(
          height: height,
          margin: EdgeInsets.only(right: isSmallScreen ? 4.0 : 8.0),
          padding: EdgeInsets.symmetric(
            horizontal: isSmallScreen ? 10.0 : 14.0,
          ),
          decoration: BoxDecoration(
            color: colors.accent,
            borderRadius: HappyTheme.pillRadius,
          ),
          child: Center(
            child: busy
                ? SizedBox(
                    width: isSmallScreen ? 16.0 : 18.0,
                    height: isSmallScreen ? 16.0 : 18.0,
                    child: CircularProgressIndicator(
                      color: colors.surface,
                      strokeWidth: 2.0,
                    ),
                  )
                : Text(
                    l10n.save,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: colors.surface,
                          fontSize: isSmallScreen ? 12.0 : 13.0,
                        ),
                  ),
          ),
        ),
      ),
    );
  }
}
