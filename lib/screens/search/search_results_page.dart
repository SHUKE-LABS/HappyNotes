import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/components/note_list/note_list_callbacks.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/note_list_provider.dart';
import 'package:happy_notes/screens/components/controllers/tag_cloud_controller.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/utils/navigation_helper.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/utils/util.dart';
import 'package:happy_notes/screens/components/floating_pagination.dart';
import 'package:happy_notes/screens/components/pagination_controls.dart';
import 'package:happy_notes/screens/components/tappable_app_bar_title.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/screens/components/create_note_fab.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/widgets/state_message.dart';
import 'package:happy_notes/dependency_injection.dart';
import 'package:happy_notes/services/note_update_coordinator.dart';

class SearchResultsPage extends StatefulWidget {
  final String query;

  const SearchResultsPage({super.key, required this.query});

  @override
  State<SearchResultsPage> createState() => _SearchResultsPageState();
}

class _SearchResultsPageState extends State<SearchResultsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigateToPage(1); // Start with page 1
    });
  }

  Future<bool> navigateToPage(int pageNumber) async {
    final searchProvider = context.read<SearchProvider>();
    if (pageNumber >= 1 && pageNumber <= searchProvider.totalPages) {
      await searchProvider.searchNotes(widget.query, pageNumber);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDesktop = MediaQuery.sizeOf(context).width >= 600;
    return Scaffold(
      key: const ValueKey<String>('e2e-search-results-page'),
      appBar: AppBar(
        title: TappableAppBarTitle(
          title: l10n.searchFor(widget.query),
          onTap: () =>
              NavigationHelper.showTagInputDialog(context, replacePage: true),
          onLongPress: () async {
            final navigator = Navigator.of(context);
            final tagCloudController = TagCloudController();
            final tagData = await tagCloudController.loadTagCloud(context);
            if (!mounted) return;
            NavigationHelper.showTagDiagram(navigator.context, tagData,
                myNotesOnly: true);
          },
        ),
        actions: [
          // Show "View as Tag" button if query is a valid tag format
          if (NavigationHelper.isValidTagFormat(widget.query))
            IconButton(
              icon: const Icon(Icons.label),
              tooltip: l10n.viewAsTag,
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        TagNotes(tag: widget.query, myNotesOnly: true),
                  ),
                );
              },
            ),
        ],
      ),
      body: Consumer<SearchProvider>(
        builder: (context, searchProvider, child) {
          return Stack(
            children: [
              _buildBody(searchProvider, isDesktop),
              if (searchProvider.totalPages > 1 && !isDesktop)
                FloatingPagination(
                  currentPage: searchProvider.currentPage,
                  totalPages: searchProvider.totalPages,
                  navigateToPage: navigateToPage,
                ),
            ],
          );
        },
      ),
      floatingActionButton: CreateNoteFAB(
        isPrivate: AppConfig.privateNoteOnlyIsEnabled,
        heroTag: 'fab_search',
      ),
    );
  }

  Widget _buildBody(SearchProvider searchProvider, bool isDesktop) {
    final l10n = context.l10n;
    if (searchProvider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (searchProvider.error != null) {
      return StateMessage(
        variant: StateMessageVariant.error,
        title: l10n.errorPrefix(searchProvider.error!),
      );
    }

    if (searchProvider.searchResults.isEmpty) {
      return StateMessage(title: l10n.noNotesFound);
    }

    return Column(
      children: [
        Expanded(
          child: ChangeNotifierProvider<NoteListProvider>.value(
            value: searchProvider,
            child: NoteList(
              groupedNotes: searchProvider.groupedNotes,
              showDateHeader: true,
              callbacks: ListItemCallbacks<Note>(
                onTap: (note) async {
                  final result = await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => NoteDetail(note: note)));
                  if (result == true && mounted) {
                    final searchProvider = context.read<SearchProvider>();
                    navigateToPage(searchProvider.currentPage);
                  }
                },
                onDoubleTap: (note) async {
                  final result = await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => NoteDetail(
                              note: note,
                              enterEditing: note.userId == UserSession().id)));
                  if (result == true && mounted) {
                    final searchProvider = context.read<SearchProvider>();
                    navigateToPage(searchProvider.currentPage);
                  }
                },
                onDelete: (note) async {
                  final result = await searchProvider.deleteNote(note.id);
                  final homeUpdate = result.isSuccess
                      ? locator<NoteUpdateCoordinator>()
                          .notifyNoteDeleted(note.id)
                      : null;
                  if (result.isSuccess && mounted) {
                    Util.showInfo(ScaffoldMessenger.of(context),
                        l10n.noteDeletedSuccessfully);
                  } else if (result.isError && mounted) {
                    Util.showError(
                        ScaffoldMessenger.of(context), result.errorMessage!);
                  }
                  await homeUpdate;
                },
                onTogglePrivacy: (note) async {
                  final result = await searchProvider.setNotePrivacy(
                      note.id, !note.isPrivate);
                  if (result.isSuccess) {
                    await locator<NoteUpdateCoordinator>()
                        .notifyNotePrivacyChanged(note.id, !note.isPrivate);
                  }
                  if (result.isError && mounted) {
                    Util.showError(
                        ScaffoldMessenger.of(context), result.errorMessage!);
                  }
                },
              ),
              noteCallbacks: NoteListCallbacks(
                onTagTap: (note, tag) =>
                    NavigationHelper.onTagTap(context, note, tag),
                onRefresh: () {
                  final searchProvider = context.read<SearchProvider>();
                  return navigateToPage(searchProvider.currentPage);
                },
              ),
              config: const ListItemConfig(
                showDate: false,
                showRestoreButton: false,
                enableDismiss: true,
              ),
            ),
          ),
        ),
        if (searchProvider.totalPages > 1 && isDesktop)
          PaginationControls(
              currentPage: searchProvider.currentPage,
              totalPages: searchProvider.totalPages,
              navigateToPage: navigateToPage),
      ],
    );
  }
}
