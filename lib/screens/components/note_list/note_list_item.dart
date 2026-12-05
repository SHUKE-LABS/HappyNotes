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
    return Stack(
      key: ValueKey<String>('e2e-note-list-item-${note.id}'),
      children: [
        GestureDetector(
          onTap: () => callbacks.onTap?.call(note),
          onDoubleTap: () => callbacks.onDoubleTap?.call(note),
          child: Container(
            color: config.backgroundColor,
            padding: config.padding ??
                const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildMetadata(context),
                SelectionArea(child: _buildNoteContent(context)),
                if ((note.tags?.isNotEmpty == true || note.isLong) &&
                    !config.showRestoreButton)
                  _buildFooter(context),
              ],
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
    final showDate = config.showDate;
    final showAuthor = config.showAuthor;
    final author =
        (note.user == null || !showAuthor || note.userId == UserSession().id)
            ? ''
            : '${note.user!.username} ';
    final date = showDate ? '${note.createdDate} ' : '';

    return Semantics(
      button: true,
      hint: context.l10n.noteMetadataHint,
      child: GestureDetector(
        onTap: () => callbacks.onTap?.call(note),
        onLongPress: () => _showJumpToNoteDialog(context),
        child: Container(
          color: Colors.transparent,
          child: Row(
            children: [
              Text(
                '- $date${note.createdTime} $author - ',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: happyColors(context).muted,
                    ),
              ),
              if (note.isPrivate) ...[
                Icon(Icons.lock,
                    color: happyColors(context).privateAccent, size: 14),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Divider(color: happyColors(context).line, thickness: 1),
              ),
              Text(
                ' ${note.id} ',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: happyColors(context).privateAccent,
                    ),
              ),
              Icon(Icons.open_in_new,
                  color: happyColors(context).accent, size: 14),
            ],
          ),
        ),
      ),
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
            children: note.tags!
                .map((tag) => TagWidget(
                      tag: tag,
                      onTap:
                          onTagTap != null ? () => onTagTap!(note, tag) : null,
                    ))
                .toList(),
          )
        else
          const Text(' '), // Keep the footer aligned when there are no tags.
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
