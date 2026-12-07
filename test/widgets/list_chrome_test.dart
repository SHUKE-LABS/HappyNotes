import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/note_list_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/date_header.dart';
import 'package:happy_notes/screens/components/floating_pagination.dart';
import 'package:happy_notes/screens/components/grouped_list_view.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/components/note_list/note_list_callbacks.dart';
import 'package:happy_notes/screens/components/page_selector.dart';
import 'package:happy_notes/screens/components/pagination_controls.dart';
import 'package:happy_notes/screens/components/controllers/tag_cloud_controller.dart';
import 'package:happy_notes/screens/home_page/home_page.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/services/note_tag_service.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/apis/note_tag_api.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:provider/provider.dart';

Widget _app(Widget child) {
  return MaterialApp(
    theme: HappyTheme.light(),
    home: Scaffold(body: child),
  );
}

Widget _localizedApp(Widget child, {required Locale locale}) {
  return MaterialApp(
    locale: locale,
    theme: HappyTheme.light(),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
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

class _NoopMemoriesProvider extends MemoriesProvider {
  _NoopMemoriesProvider() : super(NotesService());

  @override
  Future<void> setCurrentDate(String dateString) async {}

  @override
  Future<void> loadMemoriesForDate(String dateString,
      {bool forceRefresh = false}) async {}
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
    expect(
      tester.widget<InkWell>(find.byType(InkWell)).mouseCursor,
      SystemMouseCursors.click,
    );

    await tester.tap(find.text(label));
    expect(tapped, isTrue);

    await tester.pumpWidget(_app(DateHeader(date: DateTime(2024, 1, 15))));
    expect(
      tester.widget<InkWell>(find.byType(InkWell)).mouseCursor,
      SystemMouseCursors.basic,
    );
  });

  testWidgets('date headers use the Chinese calendar order', (tester) async {
    await tester.pumpWidget(
      _localizedApp(
        DateHeader(date: DateTime(2026, 12, 6)),
        locale: const Locale('zh'),
      ),
    );

    expect(find.text('- 2026年12月6日 星期日 -'), findsOneWidget);

    await tester.pumpWidget(
      _localizedApp(
        DateHeader(date: DateTime(2026, 12, 6)),
        locale: const Locale('en'),
      ),
    );

    expect(find.text('- Sunday, Dec 6, 2026 -'), findsOneWidget);
  });

  testWidgets('NoteList opens the selected day by default', (tester) async {
    final notesProvider = _PagedHomeProvider();
    final memoriesProvider = _NoopMemoriesProvider();
    addTearDown(notesProvider.dispose);
    addTearDown(memoriesProvider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NoteListProvider>.value(value: notesProvider),
          ChangeNotifierProvider<MemoriesProvider>.value(
              value: memoriesProvider),
        ],
        child: _app(
          SizedBox(
            height: 500,
            child: NoteList(
              groupedNotes: notesProvider.groupedNotes,
              showDateHeader: true,
              callbacks: const ListItemCallbacks<Note>(),
              noteCallbacks: const NoteListCallbacks(),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(DateHeader));
    await tester.pumpAndSettle();

    final memoriesOnDay = tester.widget<MemoriesOnDay>(
      find.byType(MemoriesOnDay),
    );
    expect(memoriesOnDay.date, DateTime(2024, 1, 1));
  });

  testWidgets('NoteList keeps an explicit date-header callback override',
      (tester) async {
    final notesProvider = _PagedHomeProvider();
    final memoriesProvider = _NoopMemoriesProvider();
    DateTime? tappedDate;
    addTearDown(notesProvider.dispose);
    addTearDown(memoriesProvider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NoteListProvider>.value(value: notesProvider),
          ChangeNotifierProvider<MemoriesProvider>.value(
              value: memoriesProvider),
        ],
        child: _app(
          SizedBox(
            height: 500,
            child: NoteList(
              groupedNotes: notesProvider.groupedNotes,
              showDateHeader: true,
              callbacks: const ListItemCallbacks<Note>(),
              noteCallbacks: NoteListCallbacks(
                onDateHeaderTap: (date) => tappedDate = date,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(DateHeader));
    expect(tappedDate, DateTime(2024, 1, 1));
    expect(find.byType(MemoriesOnDay), findsNothing);
  });

  testWidgets('HomePage uses the shared date-header navigation',
      (tester) async {
    final notesProvider = _PagedHomeProvider();
    final memoriesProvider = _NoopMemoriesProvider();
    addTearDown(notesProvider.dispose);
    addTearDown(memoriesProvider.dispose);
    GetIt.instance.registerSingleton<TagCloudController>(
      TagCloudController(
        noteTagService: NoteTagService(noteTagApi: NoteTagApi()),
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NotesProvider>.value(value: notesProvider),
          ChangeNotifierProvider<MemoriesProvider>.value(
              value: memoriesProvider),
        ],
        child: _app(const HomePage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DateHeader));
    await tester.pumpAndSettle();

    expect(find.byType(MemoriesOnDay), findsOneWidget);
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

  testWidgets('next-page pull fires once past the bottom threshold',
      (tester) async {
    var nextCalls = 0;
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 300,
          child: GroupedListView<int>(
            groupedItems: _listItems(),
            itemBuilder: (item) => Text('$item'),
            scrollController: controller,
            onLoadMore: () async => nextCalls++,
            canAutoLoadNext: true,
            pullUpToLoadEnabled: true,
          ),
        ),
      ),
    );

    await tester.pump();
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(nextCalls, 1);
  });

  testWidgets('pull indicators keep idle and loading copy and colours',
      (tester) async {
    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 300,
          child: GroupedListView<int>(
            groupedItems: const <String, List<int>>{
              '2024-01-01': <int>[1],
            },
            itemBuilder: (item) => Text('$item'),
            canAutoLoadNext: true,
            pullUpToLoadEnabled: true,
          ),
        ),
      ),
    );

    final idleNext = tester.widget<Text>(
      find.text('Pull up to load next page'),
    );
    expect(idleNext.style?.color, HappyColors.light.muted);

    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 300,
          child: GroupedListView<int>(
            groupedItems: const <String, List<int>>{
              '2024-01-01': <int>[1],
            },
            itemBuilder: (item) => Text('$item'),
            canAutoLoadNext: true,
            pullUpToLoadEnabled: true,
            isAutoLoading: true,
          ),
        ),
      ),
    );
    expect(find.text('Loading next page...'), findsOneWidget);
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .color,
      HappyColors.light.accent,
    );

    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 300,
          child: GroupedListView<int>(
            groupedItems: const <String, List<int>>{
              '2024-01-01': <int>[1],
            },
            itemBuilder: (item) => Text('$item'),
            canAutoLoadPrevious: true,
            pullDownToLoadEnabled: true,
            currentPage: 2,
          ),
        ),
      ),
    );
    final idlePrevious = tester.widget<Text>(
      find.text('Pull down to load previous page'),
    );
    expect(idlePrevious.style?.color, HappyColors.light.muted);

    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 300,
          child: GroupedListView<int>(
            groupedItems: const <String, List<int>>{
              '2024-01-01': <int>[1],
            },
            itemBuilder: (item) => Text('$item'),
            canAutoLoadPrevious: true,
            pullDownToLoadEnabled: true,
            currentPage: 2,
            isAutoLoading: true,
          ),
        ),
      ),
    );
    expect(find.text('Loading previous page...'), findsOneWidget);

    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 300,
          child: GroupedListView<int>(
            groupedItems: const <String, List<int>>{
              '2024-01-01': <int>[1],
            },
            itemBuilder: (item) => Text('$item'),
            canAutoLoadPrevious: true,
            pullDownToLoadEnabled: true,
            currentPage: 1,
          ),
        ),
      ),
    );
    expect(find.text('Pull down to refresh'), findsOneWidget);

    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 300,
          child: GroupedListView<int>(
            groupedItems: const <String, List<int>>{
              '2024-01-01': <int>[1],
            },
            itemBuilder: (item) => Text('$item'),
            canAutoLoadPrevious: true,
            pullDownToLoadEnabled: true,
            currentPage: 1,
            isAutoLoading: true,
          ),
        ),
      ),
    );
    expect(find.text('Refreshing...'), findsOneWidget);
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
    expect(find.text('Jump to page'), findsOneWidget);
    expect(find.text('1 ~ 3'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus,
      isTrue,
    );

    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(find.byType(PageSelector), findsNothing);
  });

  testWidgets('floating pagination buttons remain translucent', (tester) async {
    for (final currentPage in <int>[1, 2, 3]) {
      await tester.pumpWidget(
        _app(
          Stack(
            children: [
              const Positioned.fill(
                child: ColoredBox(color: Colors.white),
              ),
              const Positioned(
                left: 12,
                top: 110,
                child: Text('note under pager'),
              ),
              FloatingPagination(
                currentPage: currentPage,
                totalPages: 3,
                navigateToPage: (_) {},
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      final opacities = tester.widgetList<Opacity>(find.byType(Opacity));
      expect(opacities, hasLength(3));
      expect(opacities.every((widget) => widget.opacity <= 0.6), isTrue);
      expect(find.text('note under pager'), findsOneWidget);
    }
  });

  testWidgets('page selector fits the full localized range at 320px',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final locale in <Locale>[const Locale('en'), const Locale('zh')]) {
      await tester.pumpWidget(
        _localizedApp(
          PageSelector(
            totalPages: 999,
            onPageSelected: (_) {},
            onCancel: () {},
          ),
          locale: locale,
        ),
      );
      await tester.pumpAndSettle();

      final title = locale.languageCode == 'zh' ? '跳转到页' : 'Jump to page';
      final rangeFinder = find.text('1 ~ 999');
      expect(find.text(title), findsOneWidget);
      expect(rangeFinder, findsOneWidget);
      final range = tester.widget<Text>(rangeFinder);
      expect(range.maxLines, isNull);
      expect(range.overflow, isNull);
      expect(tester.getRect(rangeFinder).right, lessThanOrEqualTo(320));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('floating pagination disables arrows at both endpoints',
      (tester) async {
    final selectedPages = <int>[];
    await tester.pumpWidget(
      _app(
        FloatingPagination(
          currentPage: 1,
          totalPages: 3,
          navigateToPage: selectedPages.add,
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.arrow_upward));
    expect(selectedPages, isEmpty);

    await tester.pumpWidget(
      _app(
        FloatingPagination(
          currentPage: 3,
          totalPages: 3,
          navigateToPage: selectedPages.add,
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.arrow_downward));
    expect(selectedPages, isEmpty);
  });

  testWidgets('page selector validates and submits localized page numbers',
      (tester) async {
    final selectedPages = <int>[];
    await tester.pumpWidget(
      _app(
        PageSelector(
          totalPages: 5,
          onPageSelected: selectedPages.add,
          onCancel: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Jump to page'), findsOneWidget);
    expect(find.text('1 ~ 5'), findsOneWidget);
    final field = find.byType(TextField);
    await tester.enterText(field, '0');
    await tester.tap(find.text('Go'));
    await tester.pump();
    expect(find.text('Invalid page number'), findsOneWidget);
    expect(selectedPages, isEmpty);

    await tester.enterText(field, '6');
    await tester.tap(find.text('Go'));
    await tester.pump();
    expect(find.text('Invalid page number'), findsOneWidget);
    expect(selectedPages, isEmpty);

    await tester.enterText(field, '4');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump();
    expect(selectedPages, <int>[4]);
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
    await tester.tap(find.byType(TextField));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(selectedPages, <int>[1, 3, 3]);
    expect(find.byType(TextField), findsNothing);

    await tester.longPress(find.text('2 of 3'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4');
    await tester.tap(find.text('Go'));
    await tester.pump();
    expect(find.text('Invalid page number'), findsOneWidget);
    expect(selectedPages, <int>[1, 3, 3]);
    await tester.tapAt(const Offset(1, 1));
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('desktop pagination disables previous and next at endpoints',
      (tester) async {
    await tester.pumpWidget(
      _app(
        PaginationControls(
          currentPage: 1,
          totalPages: 3,
          navigateToPage: (_) {},
        ),
      ),
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Previous'),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Next'),
          )
          .onPressed,
      isNotNull,
    );

    await tester.pumpWidget(
      _app(
        PaginationControls(
          currentPage: 3,
          totalPages: 3,
          navigateToPage: (_) {},
        ),
      ),
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Previous'),
          )
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Next'),
          )
          .onPressed,
      isNull,
    );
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
