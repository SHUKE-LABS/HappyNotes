import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/ember_user_account_api.dart';
import 'package:happy_notes/apis/note_tag_api.dart';
import 'package:happy_notes/apis/telegram_settings_api.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/entities/public_note.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/screens/components/controllers/tag_cloud_controller.dart';
import 'package:happy_notes/screens/components/date_header.dart';
import 'package:happy_notes/screens/home_page/home_page.dart';
import 'package:happy_notes/screens/initial_page.dart';
import 'package:happy_notes/screens/memories/memories.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/screens/public_note/public_note_page.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/screens/search/search_tab.dart';
import 'package:happy_notes/screens/settings/ember_sync_settings.dart';
import 'package:happy_notes/screens/settings/ember_sync_settings_controller.dart';
import 'package:happy_notes/screens/settings/telegram_sync_settings.dart';
import 'package:happy_notes/screens/settings/telegram_sync_settings_controller.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/screens/tags/my_tags_page.dart';
import 'package:happy_notes/screens/trash_bin/trash_bin_page.dart';
import 'package:happy_notes/services/ember_user_account_service.dart';
import 'package:happy_notes/services/note_tag_service.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/services/telegram_settings_service.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/widgets/state_message.dart';
import 'package:provider/provider.dart';

import '../test_helpers/seq_logger_setup.dart';

class _FakeNotesProvider extends NotesProvider {
  _FakeNotesProvider({this.stateError}) : super(NotesService());

  final String? stateError;
  int refreshCalls = 0;

  @override
  String? get listError => stateError;

  @override
  Future<void> ensureInitialData() async {}

  @override
  Future<void> refreshCurrentPage() async {
    refreshCalls++;
  }
}

class _RemoteNoticeNotesProvider extends NotesProvider {
  _RemoteNoticeNotesProvider({this.syncedAt, bool showNotice = false})
      : _showNotice = showNotice,
        super(NotesService());

  final DateTime? syncedAt;
  bool _showNotice;
  int refreshCalls = 0;

  @override
  DateTime? get lastSyncedAt => syncedAt;

  @override
  bool get shouldShowRemoteChangeNotice => _showNotice;

  @override
  Future<void> ensureInitialData() async {}

  @override
  Future<void> refreshFromServer() async {
    refreshCalls++;
    _showNotice = false;
    notifyListeners();
  }
}

class _LoadingNotesProvider extends NotesProvider {
  _LoadingNotesProvider({required this.behindNotes}) : super(NotesService());

  final bool behindNotes;

  @override
  List<Note> get notes => [
        Note(
          id: 1,
          userId: 7,
          content: 'saved note',
          isPrivate: false,
          isLong: false,
          isMarkdown: false,
          createdAt: 1700000000,
          tags: const [],
        ),
      ];

  @override
  Map<String, List<Note>> get groupedNotes => {'2023-11-14': notes};

  @override
  bool get isLoadingList => true;

  @override
  bool get isRefreshingVisibleNotes => behindNotes;

  @override
  Future<void> ensureInitialData() async {}
}

class _FakeTagNotesProvider extends TagNotesProvider {
  _FakeTagNotesProvider({this.stateError}) : super(NotesService());

  final String? stateError;
  int loadCalls = 0;

  @override
  String get currentTag => 'work';

  @override
  String? get error => stateError;

  @override
  Future<void> loadTagNotes(String tag, int pageNumber) async {
    loadCalls++;
  }
}

class _PopulatedTagNotesProvider extends TagNotesProvider {
  _PopulatedTagNotesProvider() : super(NotesService());

  final Note _note = Note(
    id: 1,
    userId: 1,
    content: 'Tagged note',
    isPrivate: false,
    isLong: false,
    isMarkdown: false,
    createdAt: 1704067200,
  );

  @override
  String get currentTag => 'work';

  @override
  List<Note> get notes => <Note>[_note];

  @override
  Map<String, List<Note>> get groupedNotes => <String, List<Note>>{
        '2024-01-01': <Note>[_note],
      };

  @override
  int get totalPages => 1;

  @override
  bool get isLoading => false;

  @override
  String? get error => null;

  @override
  Future<void> loadTagNotes(String tag, int pageNumber) async {}
}

class _FakeSearchProvider extends SearchProvider {
  _FakeSearchProvider({this.stateError}) : super(NotesService());

  final String? stateError;
  int searchCalls = 0;

  @override
  String get currentQuery => 'term';

  @override
  String? get error => stateError;

  @override
  Future<void> searchNotes(String query, int pageNumber) async {
    searchCalls++;
  }
}

class _FakeTrashProvider extends TrashProvider {
  _FakeTrashProvider({this.stateError}) : super(NotesService());

  final String? stateError;
  int loadCalls = 0;

  @override
  String? get error => stateError;

  @override
  Future<void> navigateToPage(int pageNumber) async {
    loadCalls++;
  }
}

class _FakeMemoriesProvider extends MemoriesProvider {
  _FakeMemoriesProvider({this.stateError, this.dateError})
      : super(NotesService());

  final String? stateError;
  final String? dateError;
  int refreshCalls = 0;
  int dateReloadCalls = 0;
  final List<bool> dateForceRefreshes = [];

  @override
  List<Note> get memories => const [];

  @override
  bool get isLoading => false;

  @override
  String? get error => stateError;

  @override
  Future<void> loadMemories({bool forceRefresh = false}) async {}

  @override
  Future<void> refreshMemories() async {
    refreshCalls++;
  }

  @override
  Future<void> setCurrentDate(String dateString) async {}

  @override
  List<Note> memoriesOnDate(String dateString) => const [];

  @override
  String? getErrorForDate(String dateString) => dateError;

  @override
  Future<void> loadMemoriesForDate(
    String dateString, {
    bool forceRefresh = false,
  }) async {
    dateReloadCalls++;
    dateForceRefreshes.add(forceRefresh);
  }
}

class _MissingNoteProvider extends NotesProvider {
  _MissingNoteProvider() : super(NotesService());

  @override
  Future<Note?> getNote(int noteId) async => null;
}

class _FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  int retryCalls = 0;

  @override
  String? get token => null;

  @override
  bool get isAuthenticated => false;

  @override
  bool get isLoading => false;

  @override
  String? get error => 'session service unavailable';

  @override
  bool get isInitialized => true;

  @override
  int? get currentUserId => null;

  @override
  String? get currentUserEmail => null;

  @override
  Future<void> initAuth() async {}

  @override
  Future<bool> login(String username, String password) async => false;

  @override
  Future<bool> register(String username, String email, String password) async =>
      false;

  @override
  Future<bool> signInWithGoogle(String idToken) async => false;

  @override
  Future<bool> signInWithApple({
    required String identityToken,
    required String authorizationCode,
  }) async =>
      false;

  @override
  Future<bool> deleteAccount({String? password}) async => false;

  @override
  Future<void> logout() async {}

  @override
  Future<void> retryAuth() async {
    retryCalls++;
  }
}

class _FakeTagCloudController extends TagCloudController {
  _FakeTagCloudController({this.failure})
      : super(noteTagService: NoteTagService(noteTagApi: NoteTagApi()));

  final Object? failure;
  int loadCalls = 0;

  @override
  Future<Map<String, int>> loadTagCloud(BuildContext context) async {
    loadCalls++;
    if (failure != null) throw failure!;
    return const {};
  }
}

class _NoopPublicNotesService extends NotesService {
  @override
  Future<PublicNote> getPublic(int noteId) async {
    throw StateError('public note fetch should not run for a null id');
  }
}

class _EmptyTelegramController extends TelegramSyncSettingsController {
  _EmptyTelegramController()
      : super(
          telegramSettingService: TelegramSettingsService(
            telegramSettingsApi: TelegramSettingsApi(),
          ),
        );

  @override
  Future<void> getTelegramSettings(BuildContext context) async {
    telegramSettings = [];
  }
}

class _EmptyEmberController extends EmberSyncSettingsController {
  _EmptyEmberController()
      : super(
          emberUserAccountService: EmberUserAccountService(
            emberUserAccountApi: EmberUserAccountApi(dio: Dio()),
          ),
        );

  @override
  Future<bool> load(BuildContext context) async {
    emberAccounts = [];
    return true;
  }
}

Widget _app(Widget child) {
  return MaterialApp(theme: HappyTheme.light(), home: child);
}

void main() {
  setUpAll(() async {
    setupSeqLoggerForTesting();
    await dotenv.load(fileName: '.env');
  });

  setUp(() async {
    await GetIt.instance.reset();
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  group('HomePage', () {
    testWidgets('uses the shared empty state and keeps pull-to-refresh',
        (tester) async {
      GetIt.instance.registerSingleton<TagCloudController>(
        _FakeTagCloudController(),
      );
      final provider = _FakeNotesProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<NotesProvider>.value(
          value: provider,
          child: _app(const HomePage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(StateMessage), findsOneWidget);
      expect(find.text('No notes available. Create a new note to get started.'),
          findsOneWidget);
      expect(find.text('Pull down to refresh'), findsOneWidget);
      expect(find.byType(RefreshIndicator), findsOneWidget);

      final beforeRefresh = provider.refreshCalls;
      await tester.fling(
        find.byType(StateMessage),
        const Offset(0, 300),
        1000,
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(provider.refreshCalls, beforeRefresh + 1);
    });

    testWidgets('keeps the home retry callback in the error state',
        (tester) async {
      GetIt.instance.registerSingleton<TagCloudController>(
        _FakeTagCloudController(),
      );
      final provider = _FakeNotesProvider(stateError: 'network down');
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<NotesProvider>.value(
          value: provider,
          child: _app(const HomePage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unable to load notes'), findsOneWidget);
      expect(find.text('network down'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(provider.refreshCalls, 1);

      final beforeRefresh = provider.refreshCalls;
      await tester.fling(
        find.byType(StateMessage),
        const Offset(0, 300),
        1000,
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(provider.refreshCalls, beforeRefresh + 1);
    });

    for (final behindNotes in [true, false]) {
      testWidgets(
          behindNotes
              ? 'keeps saved notes visible during a background refresh'
              : 'shows the spinner while another page loads', (tester) async {
        GetIt.instance.registerSingleton<TagCloudController>(
          _FakeTagCloudController(),
        );
        final provider = _LoadingNotesProvider(behindNotes: behindNotes);
        addTearDown(provider.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<NotesProvider>.value(
            value: provider,
            child: _app(const HomePage()),
          ),
        );
        await tester.pump();

        expect(find.textContaining('saved note', findRichText: true),
            behindNotes ? findsOneWidget : findsNothing);
        expect(find.byType(CircularProgressIndicator),
            behindNotes ? findsNothing : findsOneWidget);
      });
    }

    testWidgets('does not show the last-sync timestamp or old banner',
        (tester) async {
      GetIt.instance.registerSingleton<TagCloudController>(
        _FakeTagCloudController(),
      );
      final provider = _RemoteNoticeNotesProvider(
        syncedAt: DateTime(2026, 12, 7, 7, 54),
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<NotesProvider>.value(
          value: provider,
          child: _app(const HomePage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Last synced'), findsNothing);
      expect(find.byType(MaterialBanner), findsNothing);
    });

    testWidgets('shows one remote-notes line and hides it after retry',
        (tester) async {
      GetIt.instance.registerSingleton<TagCloudController>(
        _FakeTagCloudController(),
      );
      final provider = _RemoteNoticeNotesProvider(showNotice: true);
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<NotesProvider>.value(
          value: provider,
          child: _app(const HomePage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('New notes in the cloud'), findsOneWidget);
      expect(find.byType(MaterialBanner), findsNothing);

      await tester.tap(find.text('New notes in the cloud'));
      await tester.pump();

      expect(provider.refreshCalls, 1);
      expect(find.text('New notes in the cloud'), findsNothing);
    });
  });

  group('TagNotes', () {
    testWidgets('preserves error text and retry behavior', (tester) async {
      final provider = _FakeTagNotesProvider(stateError: 'tag request failed');
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<TagNotesProvider>.value(
          value: provider,
          child: _app(const TagNotes(tag: 'work', myNotesOnly: true)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Error: tag request failed'), findsOneWidget);
      final beforeRetry = provider.loadCalls;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(provider.loadCalls, beforeRetry + 1);
    });

    testWidgets('uses the shared empty state', (tester) async {
      final provider = _FakeTagNotesProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<TagNotesProvider>.value(
          value: provider,
          child: _app(const TagNotes(tag: 'work', myNotesOnly: true)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(StateMessage), findsOneWidget);
      expect(find.text('No notes available. Create a new note to get started.'),
          findsOneWidget);
    });

    testWidgets('uses the shared date-header navigation', (tester) async {
      final tagProvider = _PopulatedTagNotesProvider();
      final memoriesProvider = _FakeMemoriesProvider();
      addTearDown(tagProvider.dispose);
      addTearDown(memoriesProvider.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<TagNotesProvider>.value(value: tagProvider),
            ChangeNotifierProvider<MemoriesProvider>.value(
                value: memoriesProvider),
          ],
          child: _app(const TagNotes(tag: 'work', myNotesOnly: true)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DateHeader));
      await tester.pumpAndSettle();

      expect(find.byType(MemoriesOnDay), findsOneWidget);
    });
  });

  group('SearchResultsPage', () {
    testWidgets('shows the error with a retry',
        (tester) async {
      final provider = _FakeSearchProvider(stateError: 'search failed');
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<SearchProvider>.value(
          value: provider,
          child: _app(const SearchResultsPage(query: 'term')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Error: search failed'), findsOneWidget);
      final beforeRetry = provider.searchCalls;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(provider.searchCalls, beforeRetry + 1);
    });

    testWidgets('uses the no-results empty state', (tester) async {
      final provider = _FakeSearchProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<SearchProvider>.value(
          value: provider,
          child: _app(const SearchResultsPage(query: 'term')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No notes found matching your query.'), findsOneWidget);
    });
  });

  group('SearchTab', () {
    testWidgets('keeps both placeholder localization strings', (tester) async {
      await tester.pumpWidget(_app(const SearchTab()));
      await tester.pumpAndSettle();

      expect(find.text('Search your notes by keyword or date'), findsOneWidget);
      expect(find.textContaining('Date formats:'), findsOneWidget);
      expect(find.byType(StateMessage), findsOneWidget);
    });

    testWidgets('keeps the placeholder scrollable with the keyboard open',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(const SearchTab()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('TrashBinPage', () {
    testWidgets('keeps the trash retry action', (tester) async {
      final provider = _FakeTrashProvider(stateError: 'trash failed');
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<TrashProvider>.value(
          value: provider,
          child: _app(const TrashBinPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Error: trash failed'), findsOneWidget);
      final beforeRetry = provider.loadCalls;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(provider.loadCalls, beforeRetry + 1);
    });

    testWidgets('uses the trash empty state', (tester) async {
      final provider = _FakeTrashProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<TrashProvider>.value(
          value: provider,
          child: _app(const TrashBinPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Trash is empty'), findsOneWidget);
    });
  });

  group('MyTagsPage', () {
    testWidgets('uses the empty copy and keeps the refresh control',
        (tester) async {
      final controller = _FakeTagCloudController();
      GetIt.instance.registerSingleton<TagCloudController>(controller);

      await tester.pumpWidget(_app(const MyTagsPage()));
      await tester.pumpAndSettle();

      expect(find.text('No tags yet'), findsOneWidget);
      expect(
        find.text('Add #tags to your notes to organize them'),
        findsOneWidget,
      );
      expect(find.byType(RefreshIndicator), findsOneWidget);
      expect(find.byTooltip('Refresh'), findsOneWidget);

      final beforeRefresh = controller.loadCalls;
      await tester.fling(
        find.byType(StateMessage),
        const Offset(0, 300),
        1000,
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(controller.loadCalls, beforeRefresh + 1);
    });

    testWidgets('keeps the tag error retry action', (tester) async {
      final controller =
          _FakeTagCloudController(failure: Exception('tag service failed'));
      GetIt.instance.registerSingleton<TagCloudController>(controller);

      await tester.pumpWidget(_app(const MyTagsPage()));
      await tester.pumpAndSettle();

      expect(find.text('Unable to load tags'), findsOneWidget);
      expect(find.textContaining('tag service failed'), findsOneWidget);
      final beforeRetry = controller.loadCalls;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(controller.loadCalls, beforeRetry + 1);

      final beforeRefresh = controller.loadCalls;
      await tester.fling(
        find.byType(StateMessage),
        const Offset(0, 300),
        1000,
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(controller.loadCalls, beforeRefresh + 1);
    });
  });

  group('Memories', () {
    testWidgets('keeps memories error retry behavior', (tester) async {
      final provider = _FakeMemoriesProvider(stateError: 'memories failed');
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<MemoriesProvider>.value(
          value: provider,
          child: _app(const Memories()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Error: memories failed'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(provider.refreshCalls, 1);
    });

    testWidgets('uses the memories empty copy', (tester) async {
      final provider = _FakeMemoriesProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<MemoriesProvider>.value(
          value: provider,
          child: _app(const Memories()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No memories available. Compose notes from now on'),
        findsOneWidget,
      );
    });
  });

  group('MemoriesOnDay', () {
    testWidgets('keeps forced date reload on error retry', (tester) async {
      final provider = _FakeMemoriesProvider(dateError: 'date load failed');
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<MemoriesProvider>.value(
          value: provider,
          child: _app(MemoriesOnDay(date: DateTime(2024, 1, 2))),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Error: date load failed'), findsOneWidget);
      final beforeRetry = provider.dateReloadCalls;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(provider.dateReloadCalls, beforeRetry + 1);
      expect(provider.dateForceRefreshes.last, isTrue);
    });

    testWidgets('keeps the no-memory copy and add-memory prompt',
        (tester) async {
      final provider = _FakeMemoriesProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<MemoriesProvider>.value(
          value: provider,
          child: _app(MemoriesOnDay(date: DateTime(2024, 1, 2))),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No memories on this day'), findsOneWidget);
      expect(
        find.text('Tap "Add Memory" to create your first memory'),
        findsOneWidget,
      );
      expect(find.text('Add Memory'), findsOneWidget);
    });
  });

  group('NoteDetail', () {
    testWidgets('uses the shared error state', (tester) async {
      final provider = _MissingNoteProvider();
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<NotesProvider>.value(
          value: provider,
          child: _app(const NoteDetail(noteId: 42)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Failed to load note'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(StateMessage), findsOneWidget);
    });
  });

  group('PublicNotePage', () {
    testWidgets('keeps the shared not-found state', (tester) async {
      await tester.pumpWidget(
        _app(
          PublicNotePage(
            noteId: null,
            notesService: _NoopPublicNotesService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Note not found'), findsOneWidget);
      expect(find.byType(StateMessage), findsOneWidget);
    });
  });

  group('InitialPage', () {
    testWidgets('keeps authentication error details and retryAuth',
        (tester) async {
      final provider = _FakeAuthProvider();

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: provider,
          child: _app(const InitialPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Authentication Error'), findsOneWidget);
      expect(find.text('session service unavailable'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(provider.retryCalls, 1);
    });
  });

  group('TelegramSyncSettings', () {
    testWidgets('keeps empty copy and AppBar Add action', (tester) async {
      GetIt.instance.registerSingleton<TelegramSyncSettingsController>(
        _EmptyTelegramController(),
      );

      await tester.pumpWidget(_app(const TelegramSyncSettings()));
      await tester.pumpAndSettle();

      expect(find.text('No Telegram Sync Settings'), findsOneWidget);
      expect(
        find.text('Tap the + button to add a new sync setting'),
        findsOneWidget,
      );
      expect(find.text('Add'), findsOneWidget);
    });
  });

  group('EmberSyncSettings', () {
    testWidgets('keeps empty copy and AppBar Add action', (tester) async {
      GetIt.instance.registerSingleton<EmberSyncSettingsController>(
        _EmptyEmberController(),
      );

      await tester.pumpWidget(_app(const EmberSyncSettings()));
      await tester.pumpAndSettle();

      expect(find.text('No Ember Accounts'), findsOneWidget);
      expect(find.text('Tap Add to configure Ember sync.'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
    });
  });
}
