import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/tag_widget.dart';
import 'package:happy_notes/utils/navigation_helper.dart';

import '../../../entities/note.dart';
import '../../../utils/timezone_helper.dart';
import '../markdown_body_here.dart';
import 'note_list.dart';
import '../../../l10n/localizations.dart';
import '../../../theme/happy_colors.dart';
import '../../../theme/happy_theme.dart';
import '../note_number_pill.dart';

class NoteListItem extends StatelessWidget {
  final Note note;
  final ListItemCallbacks<Note> callbacks;
  final ListItemConfig config;
  final void Function(Note note, String tag)? onTagTap;

  const NoteListItem({
    super.key,
    required this.note,
    required this.callbacks,
    required this.config,
    this.onTagTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: TimezoneHelper.readiness,
      builder: (context, _) {
        Widget child = _buildContent(context);
        final colors = happyColors(context);

        if (config.enableDismiss && callbacks.onDelete != null) {
          return Slidable(
            key: Key(note.id.toString()),
            endActionPane: ActionPane(
              motion: const DrawerMotion(),
              extentRatio: 0.4,
              children: [
                SlidableAction(
                  onPressed: (_) => callbacks.onTogglePrivacy?.call(note),
                  backgroundColor:
                      note.isPrivate ? colors.accent : colors.privateAccent,
                  foregroundColor: colors.surface,
                  icon: note.isPrivate ? Icons.lock_open : Icons.lock,
                  label: note.isPrivate
                      ? context.l10n.public
                      : context.l10n.private,
                ),
                SlidableAction(
                  onPressed: (_) => callbacks.onDelete!(note),
                  backgroundColor: colors.danger,
                  foregroundColor: colors.surface,
                  icon: Icons.delete,
                  label: context.l10n.delete,
                ),
              ],
            ),
            child: child,
          );
        }

        return child;
      },
    );
  }

  Widget _buildContent(BuildContext context) {
    final colors = happyColors(context);

    return Stack(
      key: ValueKey<String>('e2e-note-list-item-${note.id}'),
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => callbacks.onTap?.call(note),
          onDoubleTap: () => callbacks.onDoubleTap?.call(note),
          child: Card(
            color: config.backgroundColor ?? colors.card,
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding:
                  config.padding ?? const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildMetadata(context),
                  SelectionArea(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => callbacks.onTap?.call(note),
                      onDoubleTap: () => callbacks.onDoubleTap?.call(note),
                      child: _buildNoteContent(context),
                    ),
                  ),
                  if ((note.tags?.isNotEmpty == true || note.isLong) &&
                      !config.showRestoreButton)
                    _buildFooter(context),
                ],
              ),
            ),
          ),
        ),
        if (config.showRestoreButton && note.isDeleted)
          Positioned.fill(
            child: GestureDetector(
              onTap: () => callbacks.onRestore?.call(note),
              child: Center(
                child: Container(
                  decoration: BoxDecoration(
                    color: happyColors(context).accent,
                    borderRadius: HappyTheme.compactRadius,
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
                  child: Text(
                    context.l10n.restore,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: happyColors(context).surface,
                          fontWeight: FontWeight.w500,
                        ),
                    overflow: TextOverflow.visible,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMetadata(BuildContext context) {
    return _NoteMetadata(
      noteId: note.id,
      createdDate: note.createdDate,
      createdTime: note.createdTime,
      showDate: config.showDate,
      author: config.showAuthor &&
              note.user != null &&
              note.userId != UserSession().id
          ? note.user!.username
          : null,
      isPrivate: note.isPrivate,
      onTap: () => callbacks.onTap?.call(note),
      onLongPress: () => _showJumpToNoteDialog(context),
    );
  }

  Widget _buildNoteContent(BuildContext context) {
    final content = note.content + (note.isLong ? '...' : '');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: note.isMarkdown
          ? MarkdownBodyHere(data: content, isPrivate: note.isPrivate)
          : Text(
              content,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    height: 1.6,
                    color: note.isPrivate
                        ? happyColors(context).muted
                        : happyColors(context).ink,
                  ),
            ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (note.tags?.isNotEmpty ?? false)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: note.tags!
                .map((tag) => TagWidget(
                      tag: tag,
                      onTap:
                          onTagTap != null ? () => onTagTap!(note, tag) : null,
                    ))
                .toList(),
          )
        else
          const SizedBox.shrink(),
        if (note.isLong)
          Text(
            context.l10n.viewMore,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: happyColors(context).accent),
          ),
      ],
    );
  }

  void _showJumpToNoteDialog(BuildContext context) {
    NavigationHelper.showJumpToNoteDialog(context);
  }
}

class _NoteMetadata extends StatefulWidget {
  const _NoteMetadata({
    required this.noteId,
    required this.createdDate,
    required this.createdTime,
    required this.showDate,
    required this.author,
    required this.isPrivate,
    required this.onTap,
    required this.onLongPress,
  });

  final int noteId;
  final String createdDate;
  final String createdTime;
  final bool showDate;
  final String? author;
  final bool isPrivate;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_NoteMetadata> createState() => _NoteMetadataState();
}

class _NoteMetadataState extends State<_NoteMetadata> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (_pressed == pressed || !mounted) return;
    setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final timestamp = widget.showDate
        ? '${widget.createdDate} ${widget.createdTime}'
        : widget.createdTime;
    final timestampStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: colors.accent,
        );
    final authorStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.muted,
          fontWeight: FontWeight.w700,
        );

    return Semantics(
      button: true,
      hint: context.l10n.noteMetadataHint,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onLongPressStart: (_) => _setPressed(true),
        onLongPressEnd: (_) => _setPressed(false),
        onLongPressCancel: () => _setPressed(false),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      timestamp,
                      overflow: TextOverflow.ellipsis,
                      style: timestampStyle,
                    ),
                  ),
                  if (widget.author != null) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.author!,
                        overflow: TextOverflow.ellipsis,
                        style: authorStyle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (widget.isPrivate) ...[
              const SizedBox(width: 8),
              _PrivatePill(label: context.l10n.private),
            ],
            const SizedBox(width: 8),
            NoteNumberPill(noteId: widget.noteId, pressed: _pressed),
          ],
        ),
      ),
    );
  }
}

class _PrivatePill extends StatelessWidget {
  const _PrivatePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.privateSoft,
        borderRadius: HappyTheme.pillRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock, color: colors.privateAccent, size: 12),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.privateAccent,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}
