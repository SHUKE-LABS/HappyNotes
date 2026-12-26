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

class _SearchResultsPageState extends State<SearchResultsPage>
    with RouteAware {
  /// The page number to return to when the page on top closes.
  int _coveredPageNumber = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      UserSession.routeObserver.subscribe(this, ModalRoute.of(context)!);
      _load(1);
    });
  }

  @override
  void dispose() {
    UserSession.routeObserver.unsubscribe(this);
    super.dispose();
  }

  bool _isOwnList(SearchProvider provider) => provider.currentQuery == widget.query;

  Future<void> _load(int pageNumber) =>
      context.read<SearchProvider>().searchNotes(widget.query, pageNumber);

  @override
  void didPushNext() {
    final provider = context.read<SearchProvider>();
    if (_isOwnList(provider)) _coveredPageNumber = provider.requestedPage;
  }

  /// A page opened on top can have loaded its own list into the provider.
  /// Sign-out also empties the provider, and it must then stay empty.
  @override
  void didPopNext() {
    if (UserSession().id == null) return;
    final provider = context.read<SearchProvider>();
    if (!_isOwnList(provider) ||
        provider.requestedPage != _coveredPageNumber) {
      _load(_coveredPageNumber);
    }
  }

  /// Does nothing while the provider holds the list of a page on top.
  Future<bool> navigateToPage(int pageNumber) async {
    if (!mounted) return false;
    final provider = context.read<SearchProvider>();
    if (_isOwnList(provider) &&
        pageNumber >= 1 &&
        pageNumber <= provider.totalPages) {
      await _load(pageNumber);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDesktop = MediaQuery.sizeOf(context).width >= 600;
    final hasPaginationBar = isDesktop &&
        context.select<SearchProvider, bool>((provider) => provider.totalPages > 1);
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
          if (!_isOwnList(searchProvider)) {
            return const Center(child: CircularProgressIndicator());
          }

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
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: hasPaginationBar ? PaginationControls.height : 0,
        ),
        child: CreateNoteFAB(
          isPrivate: AppConfig.privateNoteOnlyIsEnabled,
          heroTag: 'fab_search',
        ),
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
        actionLabel: l10n.retry,
        onAction: () => _load(searchProvider.requestedPage),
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
              // The server puts the best match first.
              newestFirst: false,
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
