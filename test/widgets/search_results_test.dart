import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/floating_pagination.dart';
import 'package:happy_notes/screens/components/pagination_controls.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:provider/provider.dart';
import '../test_helpers/widget_test_harness.dart';

class _TestSearchProvider extends SearchProvider {
  _TestSearchProvider(this._totalNotes) : super(NotesService());

  final int _totalNotes;

  @override
  Future<NotesResult> fetchNotes(int pageSize, int pageNumber) async {
    return NotesResult(
      [
        Note(
          id: 1,
          userId: 1,
          content: 'Test search result',
          isPrivate: false,
          isLong: false,
          isMarkdown: false,
          createdAt: DateTime(2024, 1, 1).millisecondsSinceEpoch ~/ 1000,
        ),
      ],
      _totalNotes,
    );
  }

  @override
  bool canAutoLoadNext() => false;

  @override
  bool canAutoLoadPrevious() => false;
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
}
