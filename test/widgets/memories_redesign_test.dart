import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/providers/locale_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/screens/components/markdown_body_here.dart';
import 'package:happy_notes/screens/components/memory_list.dart';
import 'package:happy_notes/screens/components/memory_list_item.dart';
import 'package:happy_notes/screens/components/note_number_pill.dart';
import 'package:happy_notes/screens/components/date_header.dart';
import 'package:happy_notes/screens/components/note_view.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/memories/memories.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/screens/components/shared_fab.dart';
import 'package:happy_notes/services/note_tag_service.dart';
import 'package:happy_notes/services/note_update_coordinator.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/apis/note_tag_api.dart';
import 'package:happy_notes/models/tag_count.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/utils/operation_result.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/widgets/sparrow.dart';
import 'package:provider/provider.dart';

import '../test_helpers/seq_logger_setup.dart';
import 'package:shared_preferences/shared_preferences.dart';

Note _noteAt(
  DateTime date, {
  int id = 1,
  String content = 'A memory worth keeping',
  bool isPrivate = false,
  bool isMarkdown = false,
  int? dayNoteCount,
  List<String>? tags,
}) {
  return Note(
    id: id,
    userId: 7,
    content: content,
    isPrivate: isPrivate,
    isLong: false,
    isMarkdown: isMarkdown,
    createdAt:
        date.add(const Duration(hours: 12)).millisecondsSinceEpoch ~/ 1000,
    dayNoteCount: dayNoteCount,
    tags: tags,
  );
}

class _FakeMemoriesProvider extends MemoriesProvider {
  _FakeMemoriesProvider(
    Map<String, List<Note>> notesByDate, {
    List<Note>? allNotes,
    OperationResult<void>? deleteResult,
    OperationResult<void>? privacyResult,
  })  : notesByDate = Map<String, List<Note>>.from(notesByDate),
        allNotes = allNotes ?? const [],
        deleteResult = deleteResult ?? OperationResult.success(null),
        privacyResult = privacyResult ?? OperationResult.success(null),
        super(NotesService());

  final Map<String, List<Note>> notesByDate;
  final List<Note> allNotes;
  final OperationResult<void> deleteResult;
  final OperationResult<void> privacyResult;
  final List<Note> addedNotes = [];
  final List<Note> updatedNotes = [];
  final List<int> deletedIds = [];
  final List<(int, bool)> privacyChanges = [];
  final List<bool> refreshForceValues = [];
  int refreshMemoriesCalls = 0;

  @override
  Future<void> setCurrentDate(String dateString) async {}

  @override
  Future<void> loadMemoriesForDate(
    String dateString, {
    bool forceRefresh = false,
  }) async {
    refreshForceValues.add(forceRefresh);
  }

  @override
  List<Note> memoriesOnDate(String dateString) => notesByDate[dateString] ?? [];

  @override
  bool isLoadingForDate(String dateString) => false;

  @override
  String? getErrorForDate(String dateString) => null;

  @override
  List<Note> get memories => allNotes;

  @override
  Future<void> refreshMemories() async {
    refreshMemoriesCalls++;
  }

  @override
  void addMemoryToDate(String dateString, Note newNote) {
    addedNotes.add(newNote);
    notesByDate.putIfAbsent(dateString, () => []).add(newNote);
    notifyListeners();
  }

  @override
  void updateMemoryForDate(String dateString, Note updatedNote) {
    updatedNotes.add(updatedNote);
    final notes = notesByDate[dateString];
    if (notes == null) return;
    final index = notes.indexWhere((note) => note.id == updatedNote.id);
    if (index != -1) notes[index] = updatedNote;
    notifyListeners();
  }

  @override
  Future<OperationResult<void>> deleteNote(int noteId) async {
    deletedIds.add(noteId);
    return deleteResult;
  }

  @override
  Future<OperationResult<void>> setNotePrivacy(
    int noteId,
    bool isPrivate,
  ) async {
    privacyChanges.add((noteId, isPrivate));
    return privacyResult;
  }
}

class _NoopLinkedNotesProvider extends LinkedNotesProvider {
  _NoopLinkedNotesProvider() : super(NotesService());

  @override
  Future<void> loadLinkedNotes(int parentNoteId) async {}
}

class _FakeSearchProvider extends SearchProvider {
  _FakeSearchProvider() : super(NotesService());

  String? lastQuery;

  @override
  String get currentQuery => lastQuery ?? '';

  @override
  Future<void> searchNotes(String query, int pageNumber) async {
    lastQuery = query;
    notifyListeners();
  }
}

class _NoopNotesProvider extends NotesProvider {
  _NoopNotesProvider() : super(NotesService());
}

class _FakeNotesProvider extends NotesProvider {
  _FakeNotesProvider(this.note) : super(NotesService());

  final Note note;

  @override
  Future<Note?> getNote(int noteId) async => note;
}

class _FakeTagService extends NoteTagService {
  _FakeTagService() : super(noteTagApi: NoteTagApi());

  @override
  Future<List<TagCount>> getMyTagCloud() async => [
        TagCount(tag: 'work', count: 2),
      ];
}

class _MemoryNotesService extends NotesService {
  _MemoryNotesService({required this.note, required this.updatedNote});

  final Note note;
  final Note updatedNote;

  @override
  Future<Note> get(int noteId) async => note;

  @override
  Future<NotesResult> getLinkedNotes(int noteId) async =>
      NotesResult(const [], 0);

  @override
  Future<Note?> update(
    int noteId,
    String content,
    bool isPrivate,
    bool isMarkdown,
  ) async {
    return updatedNote;
  }
}

class _NoopNoteUpdateCoordinator implements NoteUpdateCoordinator {
  @override
  void notifyNoteUpdated(Note updatedNote) {}

  @override
  Future<void> notifyNoteDeleted(int noteId) async {}

  @override
  Future<void> notifyNotePrivacyChanged(int noteId, bool isPrivate) async {}

  @override
  Future<void> notifyNoteRestored() async {}
}

class _NoopTagNotesProvider extends TagNotesProvider {
  _NoopTagNotesProvider() : super(NotesService());

  @override
  String get currentTag => 'work';

  @override
  Future<void> loadTagNotes(String tag, int pageNumber) async {}
}

Widget _app(Widget child, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: LocaleProvider.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: HappyTheme.light(),
    home: child,
  );
}

void main() {
  setUpAll(setupSeqLoggerForTesting);

  testWidgets('Memories renders fixed-date postcard labels and note pills',
      (tester) async {
    final fixedNow = DateTime(2026, 12, 5, 12);
    final notes = [
      _noteAt(DateTime(2026, 12, 5), id: 10),
      _noteAt(
        DateTime(2025, 12, 5),
        id: 11,
        content:
            'This is a deliberately long memory which must stay on one line in the postcard',
      ),
    ];

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: MemoryList(
            notes: notes,
            now: () => fixedNow,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Sparrow), findsNWidgets(2));
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('1 year ago'), findsOneWidget);
    expect(find.text('Dec 5, 2026'), findsOneWidget);
    expect(find.text('Dec 5, 2025'), findsOneWidget);
    expect(find.byType(NoteNumberPill), findsNWidgets(2));

    final memoryText = tester.widget<Text>(find.textContaining(
      'This is a deliberately long memory',
    ));
    expect(memoryText.maxLines, 1);
    expect(memoryText.overflow, TextOverflow.ellipsis);
  });

  testWidgets('Memories postcard footer uses API day count with fallback', (tester) async {
    final notes = [
      _noteAt(
        DateTime(2026, 12, 5),
        id: 12,
        dayNoteCount: 10,
      ),
      _noteAt(DateTime(2026, 12, 4), id: 13),
    ];

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: MemoryList(
            notes: notes,
            now: () => DateTime(2026, 12, 6),
          ),
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10 notes'), findsOneWidget);
    expect(find.text('1 note'), findsOneWidget);
  });

  testWidgets('Memories postcard dates use natural Chinese formatting',
      (tester) async {
    final date = DateTime(2019, 12, 5);

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: MemoryList(
            notes: [_noteAt(date)],
            now: () => DateTime(2020, 12, 5),
          ),
        ),
        locale: LocaleProvider.supportedLocales[1],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2019年12月5日'), findsOneWidget);
  });

  testWidgets('Memories relative labels cover days, weeks, and months',
      (tester) async {
    final fixedNow = DateTime(2026, 12, 5, 12);
    final notes = [
      _noteAt(DateTime(2026, 12, 5), id: 20),
      _noteAt(DateTime(2026, 12, 3), id: 21),
      _noteAt(DateTime(2026, 11, 28), id: 22),
      _noteAt(DateTime(2026, 11, 4), id: 23),
    ];

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: MemoryList(notes: notes, now: () => fixedNow),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 days ago'), findsOneWidget);
    expect(find.text('1 week ago'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('1 month ago'), 400);
    await tester.pumpAndSettle();
    expect(find.text('1 month ago'), findsOneWidget);
  });

  testWidgets('MemoriesOnDay date header is fixed-time and gesture-ready',
      (tester) async {
    await GetIt.instance.reset();
    di.init();
    GetIt.instance.unregister<NoteTagService>();
    GetIt.instance.registerSingleton<NoteTagService>(_FakeTagService());
    addTearDown(() => GetIt.instance.reset());

    final fixedNow = DateTime(2026, 12, 5, 12);
    final date = DateTime(2026, 12, 5);
    final provider = _FakeMemoriesProvider({
      '20261205': [_noteAt(date)],
    });
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<MemoriesProvider>.value(
        value: provider,
        child: _app(
          MemoriesOnDay(
            date: date,
            now: () => fixedNow,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sat, Dec 5, 2026'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('1 note'), findsOneWidget);
    expect(find.byTooltip('Previous Day'), findsOneWidget);
    expect(find.byTooltip('Next Day'), findsOneWidget);
    expect(find.byTooltip('Search Date'), findsOneWidget);

    final dateText = find.text('Sat, Dec 5, 2026');
    final dateGesture = tester.widget<GestureDetector>(
      find
          .ancestor(
            of: dateText,
            matching: find.byType(GestureDetector),
          )
          .first,
    );
    expect(dateGesture.onLongPress, isNotNull);

    await tester.tap(dateText);
    await tester.pumpAndSettle();
    expect(find.text('Find Notes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.longPress(dateText);
    await tester.pumpAndSettle();
    expect(find.text('Tag Cloud'), findsOneWidget);
    expect(find.text('work'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Previous Day'));
    await tester.pumpAndSettle();
    expect(find.text('Fri, Dec 4, 2026'), findsOneWidget);
    expect(find.text('Today'), findsNothing);

    await tester.tap(find.byTooltip('Next Day'));
    await tester.pumpAndSettle();
    expect(find.text('Sat, Dec 5, 2026'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('MemoriesOnDay date header uses natural Chinese formatting',
      (tester) async {
    await GetIt.instance.reset();
    di.init();
    GetIt.instance.unregister<NoteTagService>();
    GetIt.instance.registerSingleton<NoteTagService>(_FakeTagService());
    addTearDown(() => GetIt.instance.reset());

    final date = DateTime(2026, 12, 6);
    final provider = _FakeMemoriesProvider({
      '20261206': [_noteAt(date)],
    });
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<MemoriesProvider>.value(
        value: provider,
        child: _app(
          MemoriesOnDay(date: date),
          locale: LocaleProvider.supportedLocales[1],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2026年12月6日 星期日'), findsOneWidget);
  });

  testWidgets('MemoriesOnDay search action opens date search results',
      (tester) async {
    final provider = _FakeMemoriesProvider(const {});
    final searchProvider = _FakeSearchProvider();
    addTearDown(provider.dispose);
    addTearDown(searchProvider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MemoriesProvider>.value(value: provider),
          ChangeNotifierProvider<SearchProvider>.value(value: searchProvider),
        ],
        child: _app(
          MemoriesOnDay(date: DateTime(2026, 12, 5)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Search Date'));
    await tester.pumpAndSettle();

    expect(find.byType(SearchResultsPage), findsOneWidget);
    expect(searchProvider.lastQuery, '2026-12-05');
  });

  testWidgets('MemoriesOnDay rows expose swipe actions and report failures',
      (tester) async {
    final date = DateTime(2026, 12, 5);
    final provider = _FakeMemoriesProvider(
      {
        '20261205': [_noteAt(date, id: 33)],
      },
      deleteResult: OperationResult.error('delete failed'),
      privacyResult: OperationResult.error('privacy failed'),
    );
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<MemoriesProvider>.value(
        value: provider,
        child: _app(MemoriesOnDay(date: date)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Slidable), findsOneWidget);
    expect(find.byType(DateHeader), findsNothing);

    await tester.drag(find.byType(Slidable), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(provider.deletedIds, [33]);
    expect(find.text('delete failed'), findsOneWidget);

    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.drag(find.byType(Slidable), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Private'));
    await tester.pumpAndSettle();

    expect(provider.privacyChanges, [(33, true)]);
    expect(find.text('privacy failed'), findsOneWidget);
  });

  testWidgets('MemoriesOnDay Add Memory opens a private dated NewNote',
      (tester) async {
    await di.locator.reset();
    di.init();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final memoriesProvider = _FakeMemoriesProvider(const {});
    final notesProvider = _NoopNotesProvider();
    addTearDown(memoriesProvider.dispose);
    addTearDown(notesProvider.dispose);
    addTearDown(() => di.locator.reset());

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MemoriesProvider>.value(
            value: memoriesProvider,
          ),
          ChangeNotifierProvider<NotesProvider>.value(value: notesProvider),
        ],
        child: _app(
          MemoriesOnDay(date: DateTime(2026, 12, 5)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Memory'));
    await tester.pumpAndSettle();

    expect(find.byType(NewNote), findsOneWidget);
    expect(find.text('Private note on 05-Dec-2026'), findsOneWidget);

    final saved = _noteAt(DateTime(2026, 12, 5), id: 99, isPrivate: true);
    Navigator.of(tester.element(find.byType(NewNote))).pop(saved);
    await tester.pumpAndSettle();
    expect(memoriesProvider.addedNotes, contains(saved));
  });

  testWidgets('Memories title gestures and FAB preserve navigation contracts',
      (tester) async {
    await GetIt.instance.reset();
    di.init();
    GetIt.instance.unregister<NoteTagService>();
    GetIt.instance.registerSingleton<NoteTagService>(_FakeTagService());
    AppConfig.setConfigValue(AppConstants.privateNoteOnlyIsEnabled, '0');
    addTearDown(() async {
      AppConfig.clearConfigOverrides();
      await GetIt.instance.reset();
    });

    final provider = _FakeMemoriesProvider(
      const {},
      allNotes: [_noteAt(DateTime(2026, 12, 5), id: 30)],
    );
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<MemoriesProvider>.value(
        value: provider,
        child: _app(const Memories()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Memories'));
    await tester.pumpAndSettle();
    expect(find.text('Find Notes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('My Memories'));
    await tester.pumpAndSettle();
    expect(find.text('Tag Cloud'), findsOneWidget);
    expect(find.text('work'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    final fab = tester.widget<SharedFab>(find.byType(SharedFab));
    expect(fab.heroTag, 'fab_memories');
    expect(fab.isPrivate, isFalse);

    final refresh = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    await refresh.onRefresh();
    expect(provider.refreshMemoriesCalls, 1);
  });

  testWidgets('postcard and item taps open the matching day page',
      (tester) async {
    final date = DateTime(2026, 12, 5);
    final note = _noteAt(date, id: 31, content: 'postcard item');

    Future<void> pumpList() async {
      final provider = _FakeMemoriesProvider({
        '20261205': [note]
      });
      addTearDown(provider.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoriesProvider>.value(
          value: provider,
          child: _app(
            Scaffold(
              body: MemoryList(
                notes: [note],
                now: () => DateTime(2026, 12, 6),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpList();
    await tester.tap(find.text('Dec 5, 2026'));
    await tester.pumpAndSettle();
    expect(find.byType(MemoriesOnDay), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await pumpList();
    await tester.tap(find.text('postcard item'));
    await tester.pumpAndSettle();
    expect(find.byType(MemoriesOnDay), findsOneWidget);
  });

  testWidgets('day rows route, edit owners, update cache, and refresh actions',
      (tester) async {
    await GetIt.instance.reset();
    di.init();
    final note = _noteAt(
      DateTime(2026, 12, 5),
      id: 32,
      content: 'editable day note',
      isPrivate: false,
      tags: const ['work'],
    );
    final updated = _noteAt(
      DateTime(2026, 12, 5),
      id: 32,
      content: 'updated day note',
      isPrivate: false,
      tags: const ['work'],
    );
    final service = _MemoryNotesService(note: note, updatedNote: updated);
    GetIt.instance.unregister<NotesService>();
    GetIt.instance.registerSingleton<NotesService>(service);
    GetIt.instance.registerSingleton<NoteUpdateCoordinator>(
      _NoopNoteUpdateCoordinator(),
    );
    UserSession().id = 7;
    addTearDown(() async {
      UserSession().id = null;
      await GetIt.instance.reset();
    });

    final provider = _FakeMemoriesProvider({
      '20261205': [note]
    });
    final notesProvider = _FakeNotesProvider(note);
    final linkedProvider = _NoopLinkedNotesProvider();
    final tagProvider = _NoopTagNotesProvider();
    addTearDown(provider.dispose);
    addTearDown(notesProvider.dispose);
    addTearDown(linkedProvider.dispose);
    addTearDown(tagProvider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MemoriesProvider>.value(value: provider),
          ChangeNotifierProvider<NotesProvider>.value(value: notesProvider),
          ChangeNotifierProvider<LinkedNotesProvider>.value(
            value: linkedProvider,
          ),
          ChangeNotifierProvider<TagNotesProvider>.value(value: tagProvider),
        ],
        child: _app(
          MemoriesOnDay(date: DateTime(2026, 12, 5)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(NoteNumberPill));
    await tester.pumpAndSettle();
    expect(find.byType(NoteView), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('editable day note'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('editable day note'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey<String>('e2e-note-editor')),
      'changed from day',
    );
    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-save')));
    await tester.pumpAndSettle();
    expect(provider.updatedNotes, contains(updated));

    final refresh = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    await refresh.onRefresh();
    expect(provider.refreshForceValues, contains(true));

    await tester.tap(find.text('work'));
    await tester.pumpAndSettle();
    expect(find.byType(TagNotes), findsOneWidget);
  });

  testWidgets(
      'NoteView keeps selectable markdown content and linked-note loading',
      (tester) async {
    final note = _noteAt(
      DateTime(2026, 12, 5),
      content: '[Read the source](https://example.com)',
      isMarkdown: true,
    );
    final noteModel = NoteModel(isPrivate: false, isMarkdown: true);
    final linkedProvider = _NoopLinkedNotesProvider();
    addTearDown(noteModel.dispose);
    addTearDown(linkedProvider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NoteModel>.value(value: noteModel),
          ChangeNotifierProvider<LinkedNotesProvider>.value(
            value: linkedProvider,
          ),
        ],
        child: _app(Scaffold(body: NoteView(note: note))),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.byType(MarkdownBodyHere), findsOneWidget);
    expect(find.text('Read the source'), findsOneWidget);
  });

  testWidgets('MemoryListItem keeps one-line ellipsis contract',
      (tester) async {
    final note = _noteAt(
      DateTime(2026, 12, 5),
      content: 'A very long line that must be truncated in the postcard item',
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: MemoryListItem(
            note: note,
            onTap: () {},
          ),
        ),
      ),
    );

    final text = tester.widget<Text>(find.text(note.content));
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
  });
}
