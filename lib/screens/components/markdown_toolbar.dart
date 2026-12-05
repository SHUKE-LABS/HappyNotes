import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../utils/util.dart';
import 'controllers/markdown_format_service.dart';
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
  final bool isUploading;
  final bool isPasting;
  final bool isSmallScreen;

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
    this.isUploading = false,
    this.isPasting = false,
    this.isSmallScreen = false,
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
      height: isSmallScreen ? 36.0 : 40.0,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line, width: 0.5)),
      ),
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
                    fontWeight:
                        isMarkdown ? FontWeight.bold : FontWeight.normal,
                  ),
            ),
            onTap: onToggleMarkdown,
            padding: padding,
          ),
          if (!isMarkdown) ...[
            // Non-markdown mode: only # tag button
            _buildButton(
              tooltip: l10n.tag,
              icon: Icons.tag,
              iconSize: iconSize,
              iconColor: colors.muted,
              onTap: onTagPressed,
              padding: padding,
            ),
          ],
          if (isMarkdown) ...[
            _verticalDivider(),
            // Tag
            _buildButton(
              tooltip: l10n.tag,
              icon: Icons.tag,
              iconSize: iconSize,
              onTap: onTagPressed,
              padding: padding,
            ),
            // Bold
            _buildButton(
              tooltip: l10n.bold,
              icon: Icons.format_bold,
              iconSize: iconSize,
              onTap: withRefocus(() => MarkdownFormatService.wrapSelection(
                    textController,
                    prefix: '**',
                    suffix: '**',
                    onChanged: onChanged,
                  )),
              padding: padding,
            ),
            // Paste
            if (onPaste != null && Util.isPasteBoardSupported())
              _buildButton(
                tooltip: l10n.paste,
                icon: Icons.paste,
                iconSize: iconSize - 2,
                onTap: onPaste!,
                padding: padding,
                isLoading: isPasting,
              ),
            // Image upload
            if (onImageUpload != null &&
                (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS))
              _buildButton(
                tooltip: l10n.addImage,
                icon: Icons.add_photo_alternate,
                iconSize: iconSize - 2,
                onTap: onImageUpload!,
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
              onTap: withRefocus(() => MarkdownFormatService.cycleHeading(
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
              onTap: withRefocus(() => MarkdownFormatService.wrapSelection(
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
              onTap: withRefocus(() => MarkdownFormatService.insertCodeBlock(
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
              onTap: withRefocus(() => MarkdownFormatService.toggleLinePrefix(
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
              onTap:
                  withRefocus(() => MarkdownFormatService.insertHorizontalRule(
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
              onTap: withRefocus(() => MarkdownFormatService.wrapSelection(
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
              onTap: withRefocus(() => MarkdownFormatService.wrapSelection(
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
              onTap: withRefocus(() => MarkdownFormatService.toggleLinePrefix(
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
              onTap: withRefocus(() => MarkdownFormatService.toggleLinePrefix(
                    textController,
                    prefix: '- ',
                    onChanged: onChanged,
                  )),
              padding: padding,
            ),
            _verticalDivider(),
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
                      iconColor: value.canUndo ? colors.ink : colors.disabled,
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
                      iconColor: value.canRedo ? colors.ink : colors.disabled,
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
  }) {
    final contentSize = iconSize ?? 20.0;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: isLoading ? null : onTap,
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
                  : child ??
                      Icon(icon,
                          size: contentSize,
                          color: iconColor ?? HappyTheme.ink),
            ),
          ),
        ),
      ),
    );
  }

  Widget _verticalDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: VerticalDivider(width: 1, thickness: 1, color: HappyTheme.line),
    );
  }
}
