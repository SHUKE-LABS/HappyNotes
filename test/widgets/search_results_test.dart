import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/date_header.dart';
import 'package:happy_notes/screens/components/floating_pagination.dart';
import 'package:happy_notes/screens/components/pagination_controls.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:provider/provider.dart';
import '../test_helpers/widget_test_harness.dart';

Note _note(int id, String content, int year) => Note(
      id: id,
      userId: 1,
      content: content,
      isPrivate: false,
      isLong: false,
      isMarkdown: false,
      createdAt: DateTime(year, 1, 1).millisecondsSinceEpoch ~/ 1000,
    );

class _TestSearchProvider extends SearchProvider {
  _TestSearchProvider(this._totalNotes, {List<Note>? notes})
      : _notes = notes ?? <Note>[_note(1, 'Test search result', 2024)],
        super(NotesService());

  final int _totalNotes;
  final List<Note> _notes;

  @override
  Future<NotesResult> fetchNotes(int pageSize, int pageNumber) async =>
      NotesResult(_notes, _totalNotes);

  @override
  bool canAutoLoadNext() => false;

  @override
  bool canAutoLoadPrevious() => false;
}

class _NoopMemoriesProvider extends MemoriesProvider {
  _NoopMemoriesProvider() : super(NotesService());

  @override
  void setCurrentDate(String dateString) {}

  @override
  Future<void> loadMemoriesForDate(String dateString) async {}
}

void _expectDesktopPagination(WidgetTester tester) {
  expect(find.byType(PaginationControls), findsOneWidget);
  expect(find.byType(FloatingPagination), findsNothing);
}

void _expectFloatingPagination(WidgetTester tester) {
  expect(find.byType(PaginationControls), findsNothing);
  expect(find.byType(FloatingPagination), findsOneWidget);
}

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  setUp(registerTestMocks);

  tearDown(() async {
    await GetIt.instance.reset();
  });

  testWidgets('uses the current width when choosing pagination',
      (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    final originalIsDesktop = UserSession().isDesktop;
    addTearDown(() => UserSession().isDesktop = originalIsDesktop);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(800, 600);

    final provider = _TestSearchProvider(100);
    addTearDown(provider.dispose);
    UserSession().isDesktop = false;

    await tester.pumpWidget(
      buildWidgetTestHarness(
        ChangeNotifierProvider<SearchProvider>.value(
          value: provider,
          child: const SearchResultsPage(query: 'x'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    _expectDesktopPagination(tester);

    UserSession().isDesktop = true;
    tester.view.physicalSize = const Size(400, 600);
    await tester.pumpAndSettle();

    _expectFloatingPagination(tester);
  });

  testWidgets('hides pagination when there is only one page',
      (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    final originalIsDesktop = UserSession().isDesktop;
    addTearDown(() => UserSession().isDesktop = originalIsDesktop);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(800, 600);

    final provider = _TestSearchProvider(1);
    addTearDown(provider.dispose);
    UserSession().isDesktop = false;

    await tester.pumpWidget(
      buildWidgetTestHarness(
        ChangeNotifierProvider<SearchProvider>.value(
          value: provider,
          child: const SearchResultsPage(query: 'x'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PaginationControls), findsNothing);
    expect(find.byType(FloatingPagination), findsNothing);
  });

  testWidgets('shows the best match first, also when it is older',
      (WidgetTester tester) async {
    final _TestSearchProvider provider = _TestSearchProvider(
      2,
      notes: <Note>[_note(1, 'best match', 2020), _note(2, 'weak match', 2024)],
    );
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      buildWidgetTestHarness(
        ChangeNotifierProvider<SearchProvider>.value(
          value: provider,
          child: const SearchResultsPage(query: 'x'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('best match')).dy,
      lessThan(tester.getTopLeft(find.text('weak match')).dy),
    );
  });

  testWidgets('SearchResultsPage uses the shared date-header navigation',
      (WidgetTester tester) async {
    final searchProvider = _TestSearchProvider(1);
    final memoriesProvider = _NoopMemoriesProvider();
    addTearDown(searchProvider.dispose);
    addTearDown(memoriesProvider.dispose);

    await tester.pumpWidget(
      buildWidgetTestHarness(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SearchProvider>.value(value: searchProvider),
            ChangeNotifierProvider<MemoriesProvider>.value(
                value: memoriesProvider),
          ],
          child: const SearchResultsPage(query: 'x'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DateHeader));
    await tester.pumpAndSettle();

    expect(find.byType(MemoriesOnDay), findsOneWidget);
  });
}
