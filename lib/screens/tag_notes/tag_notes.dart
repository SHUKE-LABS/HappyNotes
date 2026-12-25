import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/providers/note_list_provider.dart';
import 'package:happy_notes/screens/components/controllers/tag_cloud_controller.dart';
import '../../utils/navigation_helper.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import '../components/floating_pagination.dart';
import '../components/note_list/note_list.dart';
import '../components/note_list/note_list_callbacks.dart';
import '../components/pagination_controls.dart';
import '../account/user_session.dart';
import '../new_note/new_note.dart';
import '../components/tappable_app_bar_title.dart';
import '../../entities/note.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/screens/components/create_note_fab.dart';
import 'package:happy_notes/utils/util.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/widgets/state_message.dart';
import 'package:happy_notes/dependency_injection.dart';
import 'package:happy_notes/services/note_update_coordinator.dart';

class TagNotes extends StatefulWidget {
  final String tag;
  final bool myNotesOnly;

  const TagNotes({super.key, required this.tag, required this.myNotesOnly});

  @override
  TagNotesState createState() => TagNotesState();
}

class TagNotesState extends State<TagNotes> with RouteAware {
  /// The page number to return to when the page on top closes.
  int _coveredPageNumber = 1;
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      _isInitialized = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        UserSession.routeObserver.subscribe(this, ModalRoute.of(context)!);
        _load(1);
      });
    }
  }

  @override
  void dispose() {
    UserSession.routeObserver.unsubscribe(this);
    super.dispose();
  }

  bool _isOwnList(TagNotesProvider provider) => provider.currentTag == widget.tag;

  Future<void> _load(int pageNumber) =>
      context.read<TagNotesProvider>().loadTagNotes(widget.tag, pageNumber);

  @override
  void didPushNext() {
    final provider = context.read<TagNotesProvider>();
    if (_isOwnList(provider)) _coveredPageNumber = provider.requestedPage;
  }

  /// A page opened on top can have loaded its own list into the provider.
  /// Sign-out also empties the provider, and it must then stay empty.
  @override
  void didPopNext() {
    if (UserSession().id == null) return;
    final provider = context.read<TagNotesProvider>();
    if (!_isOwnList(provider) ||
        provider.requestedPage != _coveredPageNumber) {
      _load(_coveredPageNumber);
    }
  }

  /// Does nothing while the provider holds the list of a page on top.
  Future<bool> navigateToPage(int pageNumber) async {
    if (!mounted) return false;
    final provider = context.read<TagNotesProvider>();
    if (_isOwnList(provider) &&
        pageNumber >= 1 &&
        pageNumber <= provider.totalPages) {
      await _load(pageNumber);
      return true;
    }
    return false;
  }

  Future<bool> refreshPage() async {
    if (!mounted) return false;
    return navigateToPage(context.read<TagNotesProvider>().requestedPage);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    UserSession().isDesktop = MediaQuery.of(context).size.width >= 600;
    final hasPaginationBar = UserSession().isDesktop &&
        context.select<TagNotesProvider, bool>((provider) => provider.totalPages > 1);

    return Scaffold(
      appBar: AppBar(
        title: TappableAppBarTitle(
          title: l10n.notesWithTag(widget.tag),
          onTap: () => NavigationHelper.showTagInputDialog(context, replacePage: true),
          onLongPress: () async {
            final navigator = Navigator.of(context);
            final tagCloudController = TagCloudController();
            final tagData = await tagCloudController.loadTagCloud(context);
            // Show tag diagram on long press
            if (!mounted) return;
            NavigationHelper.showTagDiagram(navigator.context, tagData, myNotesOnly: widget.myNotesOnly);
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: l10n.searchText,
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (context) => SearchResultsPage(query: widget.tag),
                ),
              );
            },
          ),
        ],
      ),
      body: Consumer<TagNotesProvider>(
        builder: (context, tagProvider, child) {
          if (!_isOwnList(tagProvider)) {
            return const Center(child: CircularProgressIndicator());
          }

          return Stack(
            children: [
              _buildBody(),
              if (tagProvider.totalPages > 1 && !UserSession().isDesktop)
                FloatingPagination(
                  currentPage: tagProvider.currentPage,
                  totalPages: tagProvider.totalPages,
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
          heroTag: 'fab_tag',
          onPressed: () async {
            final scaffoldMessenger = ScaffoldMessenger.of(context);
            final colors = happyColors(context);
            final tagProvider = context.read<TagNotesProvider>();
            final Note? savedNote = await Navigator.push<Note>(
              context,
              MaterialPageRoute(
                builder: (context) => NewNote(
                  isPrivate: AppConfig.privateNoteOnlyIsEnabled,
                  initialTag: widget.tag,
                ),
              ),
            );

            if (savedNote != null && mounted) {
              final noteContainsTag = savedNote.tags?.contains(widget.tag) ?? false;
              if (noteContainsTag && _isOwnList(tagProvider) && tagProvider.currentPage == 1) {
                // Optimistically insert the note at the top.
                tagProvider.insertNoteIfOnFirstPage(savedNote);
              } else {
                // Fallback to success feedback when no in-place insert is applied.
                Util.showSaveSuccess(
                  scaffoldMessenger,
                  l10n.noteSavedSuccessfully,
                  colors: colors,
                );
              }
            }
          },
        ),
      ),
    );
  }

  Widget _buildBody() {
    return Consumer<TagNotesProvider>(
      builder: (context, tagProvider, child) {
        final l10n = context.l10n;
        if (tagProvider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (tagProvider.error != null) {
          return StateMessage(
            variant: StateMessageVariant.error,
            title: l10n.errorPrefix(tagProvider.error!),
            actionLabel: l10n.retry,
            onAction: () => _load(tagProvider.requestedPage),
          );
        }

        if (tagProvider.notes.isEmpty) {
          return StateMessage(title: l10n.noNotesAvailable);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ChangeNotifierProvider<NoteListProvider>.value(
                value: tagProvider,
                child: NoteList(
                  groupedNotes: tagProvider.groupedNotes,
                  showDateHeader: true,
                  callbacks: ListItemCallbacks<Note>(
                    onTap: (note) async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => NoteDetail(note: note),
                        ),
                      );
                      await refreshPage();
                    },
                    onDoubleTap: (note) async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => NoteDetail(note: note, enterEditing: note.userId == UserSession().id),
                        ),
                      );
                      refreshPage();
                    },
                    onDelete: (note) async {
                      final messenger = ScaffoldMessenger.of(context);
                      final result = await tagProvider.deleteNote(note.id);
                      if (result.isSuccess) {
                        await locator<NoteUpdateCoordinator>()
                            .notifyNoteDeleted(note.id);
                      }
                      if (result.isError && mounted) {
                        messenger.showSnackBar(
                            SnackBar(content: Text(l10n.deleteFailedWithError(result.errorMessage!))));
                      }
                      await refreshPage();
                    },
                    onTogglePrivacy: (note) async {
                      final messenger = ScaffoldMessenger.of(context);
                      final result = await tagProvider.setNotePrivacy(note.id, !note.isPrivate);
                      if (result.isSuccess) {
                        await locator<NoteUpdateCoordinator>()
                            .notifyNotePrivacyChanged(note.id, !note.isPrivate);
                      }
                      if (result.isError && mounted) {
                        messenger.showSnackBar(
                            SnackBar(content: Text(l10n.togglePrivacyFailedWithError(result.errorMessage!))));
                      }
                    },
                  ),
                  noteCallbacks: NoteListCallbacks(
                    onTagTap: (note, tag) => NavigationHelper.onTagTap(context, note, tag),
                    onRefresh: refreshPage,
                  ),
                  config: const ListItemConfig(
                    showDate: false,
                    showRestoreButton: false,
                    enableDismiss: true,
                  ),
                ),
              ),
            ),
            if (tagProvider.totalPages > 1 && UserSession().isDesktop)
              PaginationControls(
                currentPage: tagProvider.currentPage,
                totalPages: tagProvider.totalPages,
                navigateToPage: navigateToPage,
              ),
          ],
        );
      },
    );
  }
}
