import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/date_header.dart';
import 'package:happy_notes/screens/components/floating_pagination.dart';
import 'package:happy_notes/screens/components/grouped_list_view.dart';
import 'package:happy_notes/screens/components/page_selector.dart';
import 'package:happy_notes/screens/components/pagination_controls.dart';
import 'package:happy_notes/screens/components/controllers/tag_cloud_controller.dart';
import 'package:happy_notes/screens/home_page/home_page.dart';
import 'package:happy_notes/services/note_tag_service.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/apis/note_tag_api.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:provider/provider.dart';

Widget _app(Widget child) {
  return MaterialApp(
    theme: HappyTheme.light(),
    home: Scaffold(body: child),
  );
}

Map<String, List<int>> _listItems({int count = 30}) {
  return <String, List<int>>{
    '2024-01-01': List<int>.generate(count, (index) => index),
  };
}

class _PagedHomeProvider extends NotesProvider {
  _PagedHomeProvider() : super(NotesService());

  final Note _note = Note(
    id: 1,
    userId: 1,
    content: 'A test note',
    isPrivate: false,
    isLong: false,
    isMarkdown: false,
    createdAt: 1704067200,
  );

  @override
  List<Note> get notes => <Note>[_note];

  @override
  Map<String, List<Note>> get groupedNotes => <String, List<Note>>{
        '2024-01-01': <Note>[_note],
      };

  @override
  int get totalPages => 2;

  @override
  bool get isLoadingList => false;

  @override
  String? get listError => null;

  @override
  Future<void> ensureInitialData() async {}

  @override
  Future<void> refreshCurrentPage() async {}
}

void main() {
  tearDown(() async {
    await GetIt.instance.reset();
  });

  testWidgets('date headers keep locale formatting, theme typography, and tap',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _app(
        DateHeader(
          date: DateTime(2024, 1, 15),
          onTap: () => tapped = true,
        ),
      ),
    );

    const label = '- Monday, Jan 15, 2024 -';
    final text = tester.widget<Text>(find.text(label));
    expect(text.style?.fontFamily, 'Baloo 2');
    expect(text.style?.fontWeight, FontWeight.w800);

    await tester.tap(find.text(label));
    expect(tapped, isTrue);
  });

  testWidgets('grouped list orders date groups newest first', (tester) async {
    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 500,
          child: GroupedListView<String>(
            groupedItems: const <String, List<String>>{
              '2024-01-01': <String>['old note'],
              '2024-02-01': <String>['new note'],
            },
            headerBuilder: (key, date) => Text(key),
            itemBuilder: (item) => Text(item),
          ),
        ),
      ),
    );

    final newestHeader = tester.getTopLeft(find.text('2024-02-01')).dy;
    final oldestHeader = tester.getTopLeft(find.text('2024-01-01')).dy;
    expect(newestHeader, lessThan(oldestHeader));
    expect(find.text('new note'), findsOneWidget);
    expect(find.text('old note'), findsOneWidget);
  });

  testWidgets('page-one pull refresh fires once for a real edge drag',
      (tester) async {
    var refreshCalls = 0;
    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 300,
          child: GroupedListView<int>(
            groupedItems: _listItems(),
            itemBuilder: (item) => Text('$item'),
            onRefresh: () async => refreshCalls++,
            pullDownToLoadEnabled: true,
            currentPage: 1,
          ),
        ),
      ),
    );

    await tester.drag(find.byType(ListView), const Offset(0, 180));
    await tester.pumpAndSettle();
    expect(refreshCalls, 1);
  });

  testWidgets('previous-page pull fires once past the top threshold',
      (tester) async {
    var previousCalls = 0;
    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 300,
          child: GroupedListView<int>(
            groupedItems: _listItems(),
            itemBuilder: (item) => Text('$item'),
            onLoadPrevious: () async => previousCalls++,
            canAutoLoadPrevious: true,
            pullDownToLoadEnabled: true,
            currentPage: 2,
          ),
        ),
      ),
    );

    await tester.drag(find.byType(ListView), const Offset(0, 180));
    await tester.pumpAndSettle();
    expect(previousCalls, 1);
  });

  testWidgets('floating pagination uses pill controls and keeps long press',
      (tester) async {
    final selectedPages = <int>[];
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 300,
          height: 500,
          child: FloatingPagination(
            currentPage: 2,
            totalPages: 3,
            navigateToPage: selectedPages.add,
          ),
        ),
      ),
    );

    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_upward));
    expect(selectedPages, <int>[1]);

    await tester.longPress(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.byType(PageSelector), findsOneWidget);

    await tester.tapAt(const Offset(1, 1));
    await tester.pump();
    expect(find.byType(PageSelector), findsNothing);
  });

  testWidgets('desktop pagination keeps endpoint states and page jump entry',
      (tester) async {
    final selectedPages = <int>[];
    await tester.pumpWidget(
      _app(
        PaginationControls(
          currentPage: 2,
          totalPages: 3,
          navigateToPage: selectedPages.add,
        ),
      ),
    );

    expect(find.text('2 of 3'), findsOneWidget);
    await tester.tap(find.text('Previous'));
    await tester.tap(find.text('Next'));
    expect(selectedPages, <int>[1, 3]);

    await tester.longPress(find.text('2 of 3'));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '3');
    await tester.tap(find.text('Go'));
    await tester.pump();
    expect(selectedPages, <int>[1, 3, 3]);
    expect(find.byType(TextField), findsNothing);

    await tester.longPress(find.text('2 of 3'));
    await tester.pump();
    await tester.tapAt(const Offset(1, 1));
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('home pagination follows the 600 px responsive cutoff',
      (tester) async {
    addTearDown(tester.view.reset);
    final originalIsDesktop = UserSession().isDesktop;
    addTearDown(() => UserSession().isDesktop = originalIsDesktop);
    tester.view.devicePixelRatio = 1;
    final provider = _PagedHomeProvider();
    addTearDown(provider.dispose);
    GetIt.instance.registerSingleton<TagCloudController>(
      TagCloudController(
        noteTagService: NoteTagService(noteTagApi: NoteTagApi()),
      ),
    );

    tester.view.physicalSize = const Size(390, 600);
    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: provider,
        child: _app(const HomePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FloatingPagination), findsOneWidget);
    expect(find.byType(PaginationControls), findsNothing);

    tester.view.physicalSize = const Size(800, 600);
    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: provider,
        child: _app(const HomePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PaginationControls), findsOneWidget);
    expect(find.byType(FloatingPagination), findsNothing);
  });
}
