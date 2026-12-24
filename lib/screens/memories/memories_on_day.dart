import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../components/controllers/tag_cloud_controller.dart';
import '../../dependency_injection.dart';
import '../../providers/memories_provider.dart';
import '../../services/note_update_coordinator.dart';
import '../../providers/note_list_provider.dart';
import '../../utils/navigation_helper.dart';
import '../../utils/calendar_date.dart';
import '../../utils/date_format_helper.dart';
import '../../utils/timezone_helper.dart';
import '../search/search_results_page.dart';
import '../../utils/util.dart';
import '../account/user_session.dart';
import '../../entities/note.dart';
import '../new_note/new_note.dart';
import '../note_detail/note_detail.dart';
import '../components/note_list/note_list.dart';
import '../components/note_list/note_list_callbacks.dart';
import '../components/shared_fab.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import '../../widgets/state_message.dart';

class MemoriesOnDay extends StatefulWidget {
  final DateTime date;
  final DateTime Function()? now;

  const MemoriesOnDay({
    Key? key,
    required this.date,
    this.now,
  }) : super(key: key);

  @override
  MemoriesOnDayState createState() => MemoriesOnDayState();
}

class MemoriesOnDayState extends State<MemoriesOnDay> with RouteAware {
  bool _hasInitialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      UserSession.routeObserver.subscribe(this, ModalRoute.of(context)!);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Auto-load memories for the date when widget initializes
    if (!_hasInitialized) {
      _hasInitialized = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final provider = context.read<MemoriesProvider>();
        final dateString = DateFormat('yyyyMMdd').format(widget.date);
        await provider.setCurrentDate(dateString);
        await provider.loadMemoriesForDate(dateString);
      });
    }
  }

  @override
  void dispose() {
    UserSession.routeObserver.unsubscribe(this);
    super.dispose();
  }

  void _navigateToDate(DateTime date) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => MemoriesOnDay(date: date, now: widget.now),
      ),
    );
  }

  void _goToPreviousDay() {
    final previousDay = addCalendarDays(widget.date, -1);
    _navigateToDate(previousDay);
  }

  void _goToNextDay() {
    final nextDay = addCalendarDays(widget.date, 1);
    _navigateToDate(nextDay);
  }

  void _onNoteSaved(Note savedNote) {
    final provider = context.read<MemoriesProvider>();
    final dateString = DateFormat('yyyyMMdd').format(widget.date);
    provider.addMemoryToDate(dateString, savedNote);
  }

  void _onNoteUpdated(Note updatedNote) {
    final provider = context.read<MemoriesProvider>();
    final dateString = DateFormat('yyyyMMdd').format(widget.date);
    provider.updateMemoryForDate(dateString, updatedNote);
  }

  DateTime _currentDate() => widget.now?.call() ?? DateTime.now();

  bool _isToday() {
    final now = _currentDate();
    return widget.date.year == now.year &&
        widget.date.month == now.month &&
        widget.date.day == now.day;
  }

  Future<void> _openAddMemory() async {
    final newNote = await Navigator.push<Note>(
      context,
      MaterialPageRoute(
        builder: (context) => NewNote(isPrivate: true, date: widget.date),
      ),
    );
    if (newNote != null && mounted) {
      _onNoteSaved(newNote);
    }
  }

  Future<void> _showTagCloud() async {
    final navigator = Navigator.of(context);
    final tagCloudController = TagCloudController();
    final tagData = await tagCloudController.loadTagCloud(context);
    if (!mounted) return;
    NavigationHelper.showTagDiagram(navigator.context, tagData);
  }

  void _searchDate() {
    final dateString = DateFormat('yyyy-MM-dd').format(widget.date);
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => SearchResultsPage(query: dateString),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: l10n.searchDate,
            onPressed: _searchDate,
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: TimezoneHelper.readiness,
        builder: (context, _) => Consumer<MemoriesProvider>(
          builder: (context, provider, child) {
            final dateString = DateFormat('yyyyMMdd').format(widget.date);
            final isLoading = provider.isLoadingForDate(dateString);
            final notes = provider.memoriesOnDate(dateString);
            final error = provider.getErrorForDate(dateString);

            return Column(
              children: [
                _buildDateHeader(context, locale, notes.length),
                Expanded(child: _buildBody(isLoading, notes, error)),
              ],
            );
          },
        ),
      ),
      floatingActionButton: SharedFab(
        icon: Icons.add,
        isPrivate: true,
        busy: false,
        label: l10n.addMemory,
        heroTag: 'fab_memories_on_day',
        onPressed: _openAddMemory,
      ),
    );
  }

  Widget _buildDateHeader(
    BuildContext context,
    String locale,
    int noteCount,
  ) {
    final l10n = context.l10n;
    final dateStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
          fontSize: 18,
          color: happyColors(context).ink,
        );
    final chipStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: happyColors(context).ink,
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: _goToPreviousDay,
            tooltip: l10n.previousDay,
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: DateFormat('yyyy-MM-dd', locale).format(widget.date),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => NavigationHelper.showTagInputDialog(context),
                onLongPress: _showTagCloud,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          DateFormatHelper.format(
                            widget.date,
                            locale,
                            UserDateFormat.memoriesDayHeader,
                          ),
                          style: dateStyle,
                        ),
                        if (_isToday()) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: happyColors(context).tagBackground,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(l10n.today, style: chipStyle),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.dayNoteCount(noteCount),
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: happyColors(context).muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: _goToNextDay,
            tooltip: l10n.nextDay,
          ),
        ],
      ),
    );
  }

  Widget _buildBody(bool isLoading, List<Note> notes, String? error) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (error != null) {
      return StateMessage(
        variant: StateMessageVariant.error,
        title: context.l10n.errorPrefix(error),
        actionLabel: context.l10n.retry,
        onAction: () {
          final provider = context.read<MemoriesProvider>();
          final dateString = DateFormat('yyyyMMdd').format(widget.date);
          provider.loadMemoriesForDate(dateString, forceRefresh: true);
        },
      );
    }

    if (notes.isEmpty) {
      return StateMessage(
        title: context.l10n.noMemoriesOnDay,
        subtitle: context.l10n.tapAddMemory,
      );
    }

    // Group notes by date for consistent display
    final groupedNotes = <String, List<Note>>{};
    for (final note in notes) {
      final dateKey = note.createdDate;
      groupedNotes[dateKey] = groupedNotes[dateKey] ?? [];
      groupedNotes[dateKey]!.add(note);
    }

    // Wrap NoteList with Provider to expose MemoriesProvider as NoteListProvider
    final memoriesProvider = context.read<MemoriesProvider>();

    return ChangeNotifierProvider<NoteListProvider>.value(
      value: memoriesProvider,
      child: NoteList(
        groupedNotes: groupedNotes,
        showDateHeader:
            false, // Remove duplicate date header since we have fixed header above
        callbacks: ListItemCallbacks<Note>(
          onTap: (note) async {
            await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (context) => NoteDetail(note: note),
              ),
            );
            // No need to reload - NoteDetail in view mode doesn't change data
          },
          onDoubleTap: (note) async {
            await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (context) => NoteDetail(
                  note: note,
                  enterEditing: note.userId == UserSession().id,
                  onNoteSaved: _onNoteUpdated,
                ),
              ),
            );
            // The callback will handle cache updates automatically
          },
          onDelete: (note) async {
            final provider = context.read<MemoriesProvider>();
            final result = await provider.deleteNote(note.id);
            if (result.isSuccess) {
              await locator<NoteUpdateCoordinator>().notifyNoteDeleted(note.id);
            }
            if (!result.isSuccess && mounted) {
              Util.showError(
                  ScaffoldMessenger.of(context), result.errorMessage!);
            }
          },
          onTogglePrivacy: (note) async {
            final provider = context.read<MemoriesProvider>();
            final result =
                await provider.setNotePrivacy(note.id, !note.isPrivate);
            if (result.isSuccess) {
              await locator<NoteUpdateCoordinator>()
                  .notifyNotePrivacyChanged(note.id, !note.isPrivate);
            }
            if (!result.isSuccess && mounted) {
              Util.showError(
                  ScaffoldMessenger.of(context), result.errorMessage!);
            }
          },
        ),
        noteCallbacks: NoteListCallbacks(
          onTagTap: (note, tag) =>
              NavigationHelper.onTagTap(context, note, tag),
          onRefresh: () async {
            final provider = context.read<MemoriesProvider>();
            final dateString = DateFormat('yyyyMMdd').format(widget.date);
            await provider.loadMemoriesForDate(dateString, forceRefresh: true);
          },
        ),
        config: const ListItemConfig(
          showDate: false,
          showAuthor: false,
          showRestoreButton: false,
          enableDismiss: true,
        ),
      ),
    );
  }
}
