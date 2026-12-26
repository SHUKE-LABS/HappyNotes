import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import '../../../entities/note.dart';
import '../../../providers/note_list_provider.dart';
import '../date_header.dart';
import '../grouped_list_view.dart';
import '../shared_fab.dart';
import '../../memories/memories_on_day.dart';
import 'note_list_item.dart';
import 'note_list_callbacks.dart';

class NoteList extends StatelessWidget {
  final Map<String, List<Note>> groupedNotes;
  final ListItemCallbacks<Note> callbacks;
  final NoteListCallbacks noteCallbacks;
  final ListItemConfig config;
  final bool showDateHeader;
  final ScrollController? scrollController;

  /// Shows the newest day first. Otherwise the days keep the order of
  /// [groupedNotes].
  final bool newestFirst;

  /// Empty space below the last note. A page without an add button passes 0.
  final double bottomClearance;

  const NoteList({
    super.key,
    required this.groupedNotes,
    required this.callbacks,
    required this.noteCallbacks,
    this.config = const ListItemConfig(),
    this.showDateHeader = false,
    this.scrollController,
    this.newestFirst = true,
    this.bottomClearance = SharedFab.listClearance,
  });

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<NoteListProvider>(context, listen: false);
    final void Function(DateTime) onDateHeaderTap =
        noteCallbacks.onDateHeaderTap ??
            (date) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => MemoriesOnDay(date: date),
                ),
              );
            };

    // Enable pull gestures for mobile platforms or web environments with touch capability
    final isMobile = (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS) ||
        kIsWeb; // Simplified web check - assume web users have touch capability

    return GroupedListView<Note>(
      groupedItems: groupedNotes,
      newestFirst: newestFirst,
      scrollController: scrollController,
      onRefresh: noteCallbacks.onRefresh,
      itemBuilder: (note) => NoteListItem(
        note: note,
        callbacks: callbacks,
        config: config,
        onTagTap: noteCallbacks.onTagTap,
      ),
      headerBuilder: showDateHeader
          ? (dateKey, date) => DateHeader(
                date: date,
                onTap: () => onDateHeaderTap(date),
              )
          : null,
      canAutoLoadNext: provider.canAutoLoadNext(),
      isAutoLoading: provider.isAutoLoading,
      onLoadMore: provider.autoLoadNext,
      pullUpToLoadEnabled: isMobile,
      bottomClearance: bottomClearance,

      // Pull-down functionality
      canAutoLoadPrevious: provider.canAutoLoadPrevious(),
      onLoadPrevious: provider.autoLoadPrevious,
      pullDownToLoadEnabled: isMobile,
      currentPage: provider.currentPage,
    );
  }
}

class ListItemConfig {
  final bool showDate;
  final bool showAuthor;
  final bool showRestoreButton;
  final bool enableDismiss;
  final Color? backgroundColor;
  final EdgeInsets? padding;

  const ListItemConfig({
    this.showDate = false,
    this.showAuthor = false,
    this.showRestoreButton = false,
    this.enableDismiss = false,
    this.backgroundColor,
    this.padding,
  });
}

// 3. Simplified callbacks
class ListItemCallbacks<T> {
  final void Function(T item)? onTap;
  final void Function(T item)? onDoubleTap;
  final void Function(T item)? onDelete;
  final void Function(T item)? onRestore;
  final void Function(T item)? onTogglePrivacy;
  final Future<bool> Function(DismissDirection)? confirmDismiss;

  const ListItemCallbacks({
    this.onTap,
    this.onDoubleTap,
    this.onDelete,
    this.onRestore,
    this.onTogglePrivacy,
    this.confirmDismiss,
  });
}
