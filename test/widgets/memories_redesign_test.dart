import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/screens/components/markdown_body_here.dart';
import 'package:happy_notes/screens/components/memory_list.dart';
import 'package:happy_notes/screens/components/memory_list_item.dart';
import 'package:happy_notes/screens/components/note_number_pill.dart';
import 'package:happy_notes/screens/components/note_view.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/widgets/sparrow.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Note _noteAt(
  DateTime date, {
  int id = 1,
  String content = 'A memory worth keeping',
  bool isPrivate = false,
  bool isMarkdown = false,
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
  );
}

class _FakeMemoriesProvider extends MemoriesProvider {
  _FakeMemoriesProvider(this.notesByDate) : super(NotesService());

  final Map<String, List<Note>> notesByDate;

  @override
  Future<void> setCurrentDate(String dateString) async {}

  @override
  Future<void> loadMemoriesForDate(
    String dateString, {
    bool forceRefresh = false,
  }) async {}

  @override
  List<Note> memoriesOnDate(String dateString) => notesByDate[dateString] ?? [];

  @override
  bool isLoadingForDate(String dateString) => false;

  @override
  String? getErrorForDate(String dateString) => null;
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
  Future<void> searchNotes(String query, int pageNumber) async {
    lastQuery = query;
  }
}

class _NoopNotesProvider extends NotesProvider {
  _NoopNotesProvider() : super(NotesService());
}

Widget _app(Widget child) {
  return MaterialApp(
    theme: HappyTheme.light(),
    home: child,
  );
}

void main() {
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
    expect(find.text('5 Dec 2026'), findsOneWidget);
    expect(find.text('5 Dec 2025'), findsOneWidget);
    expect(find.byType(NoteNumberPill), findsNWidgets(2));

    final memoryText = tester.widget<Text>(find.textContaining(
      'This is a deliberately long memory',
    ));
    expect(memoryText.maxLines, 1);
    expect(memoryText.overflow, TextOverflow.ellipsis);
  });

  testWidgets('MemoriesOnDay date header is fixed-time and gesture-ready',
      (tester) async {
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

    expect(find.text('Sat, 5 Dec'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('1 note'), findsOneWidget);
    expect(find.byTooltip('Previous Day'), findsOneWidget);
    expect(find.byTooltip('Next Day'), findsOneWidget);
    expect(find.byTooltip('Search Date'), findsOneWidget);

    final dateText = find.text('Sat, 5 Dec');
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

    await tester.tap(find.byTooltip('Previous Day'));
    await tester.pumpAndSettle();
    expect(find.text('Fri, 4 Dec'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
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
