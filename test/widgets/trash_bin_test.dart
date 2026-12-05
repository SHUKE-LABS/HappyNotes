import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/date_header.dart';
import 'package:happy_notes/screens/components/floating_pagination.dart';
import 'package:happy_notes/screens/components/pagination_controls.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/trash_bin/trash_bin_page.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:provider/provider.dart';
import '../test_helpers/widget_test_harness.dart';

class _TestTrashProvider extends TrashProvider {
  _TestTrashProvider(this._totalNotes) : super(NotesService());

  final int _totalNotes;

  @override
  Future<NotesResult> fetchNotes(int pageSize, int pageNumber) async {
    return NotesResult(
      [
        Note(
          id: 1,
          userId: 1,
          content: 'Test deleted note',
          isPrivate: false,
          isLong: false,
          isMarkdown: false,
          createdAt: DateTime(2024, 1, 1).millisecondsSinceEpoch ~/ 1000,
          deletedAt: DateTime(2024, 1, 2).millisecondsSinceEpoch ~/ 1000,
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

class _NoopMemoriesProvider extends MemoriesProvider {
  _NoopMemoriesProvider() : super(NotesService());

  @override
  Future<void> setCurrentDate(String dateString) async {}

  @override
  Future<void> loadMemoriesForDate(String dateString,
      {bool forceRefresh = false}) async {}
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

  testWidgets('TrashBinPage renders without error',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      buildWidgetTestHarness(const TrashBinPage()),
    );

    // Wait for initial async operations to complete
    await tester.pumpAndSettle();

    expect(find.byType(TrashBinPage), findsOneWidget);
  });

  testWidgets('uses the current width when choosing pagination',
      (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    final originalIsDesktop = UserSession().isDesktop;
    addTearDown(() => UserSession().isDesktop = originalIsDesktop);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(800, 600);

    final provider = _TestTrashProvider(100);
    addTearDown(provider.dispose);
    UserSession().isDesktop = false;

    await tester.pumpWidget(
      buildWidgetTestHarness(
        ChangeNotifierProvider<TrashProvider>.value(
          value: provider,
          child: const TrashBinPage(),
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

    final provider = _TestTrashProvider(1);
    addTearDown(provider.dispose);
    UserSession().isDesktop = false;

    await tester.pumpWidget(
      buildWidgetTestHarness(
        ChangeNotifierProvider<TrashProvider>.value(
          value: provider,
          child: const TrashBinPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PaginationControls), findsNothing);
    expect(find.byType(FloatingPagination), findsNothing);
  });

  testWidgets('TrashBinPage uses the shared date-header navigation',
      (WidgetTester tester) async {
    final trashProvider = _TestTrashProvider(1);
    final memoriesProvider = _NoopMemoriesProvider();
    addTearDown(trashProvider.dispose);
    addTearDown(memoriesProvider.dispose);

    await tester.pumpWidget(
      buildWidgetTestHarness(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<TrashProvider>.value(value: trashProvider),
            ChangeNotifierProvider<MemoriesProvider>.value(
                value: memoriesProvider),
          ],
          child: const TrashBinPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DateHeader));
    await tester.pumpAndSettle();

    expect(find.byType(MemoriesOnDay), findsOneWidget);
  });
}
