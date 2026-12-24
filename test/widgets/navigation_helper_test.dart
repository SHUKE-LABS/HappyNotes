import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/note_tag_api.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/tag_count.dart';
import 'package:happy_notes/screens/components/controllers/tag_cloud_controller.dart';
import 'package:happy_notes/screens/components/tappable_app_bar_title.dart';
import 'package:happy_notes/screens/home_page/home_page.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/services/note_tag_service.dart';
import 'package:happy_notes/utils/navigation_helper.dart';
import 'package:happy_notes/widgets/happy_dialog.dart';

import '../test_helpers/widget_test_harness.dart';

class _FakeTagService extends NoteTagService {
  _FakeTagService() : super(noteTagApi: NoteTagApi());

  @override
  Future<List<TagCount>> getMyTagCloud() async => [
        TagCount(tag: 'work', count: 1),
      ];
}

class _RecordingObserver extends NavigatorObserver {
  int pushCount = 0;
  int replacementCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushCount++;
    super.didPush(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    replacementCount++;
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}

class _NavigationHost extends StatelessWidget {
  const _NavigationHost({
    required this.body,
    required this.navigatorKey,
    required this.scaffoldKey,
    required this.observer,
  });

  final Widget body;
  final GlobalKey<NavigatorState> navigatorKey;
  final GlobalKey<ScaffoldState> scaffoldKey;
  final NavigatorObserver observer;

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navigatorKey,
      observers: [observer],
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => Scaffold(key: scaffoldKey, body: body),
      ),
    );
  }
}

Widget _harness(Widget child) {
  final widget = buildWidgetTestHarness(child);
  final service = _FakeTagService();
  if (GetIt.instance.isRegistered<NoteTagService>()) {
    GetIt.instance.unregister<NoteTagService>();
  }
  GetIt.instance.registerSingleton<NoteTagService>(service);
  if (GetIt.instance.isRegistered<TagCloudController>()) {
    GetIt.instance.unregister<TagCloudController>();
  }
  GetIt.instance.registerSingleton<TagCloudController>(
    TagCloudController(noteTagService: service),
  );
  return widget;
}

Future<BuildContext> _pumpNavigationHost(
  WidgetTester tester, {
  required _RecordingObserver observer,
  required GlobalKey<NavigatorState> navigatorKey,
  required GlobalKey<ScaffoldState> scaffoldKey,
}) async {
  await tester.pumpWidget(
    _harness(
      _NavigationHost(
        body: const SizedBox(),
        navigatorKey: navigatorKey,
        scaffoldKey: scaffoldKey,
        observer: observer,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.element(find.byKey(scaffoldKey));
}

Note _navigationNote() => Note(
      id: 42,
      userId: 1,
      content: 'Navigation test note',
      isPrivate: false,
      isLong: false,
      isMarkdown: false,
      createdAt: 1700000000,
    );

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  setUp(registerTestMocks);

  tearDown(() async {
    await GetIt.instance.reset();
  });

  testWidgets('Find parses dates, searches text, and honors replacement',
      (tester) async {
    final observer = _RecordingObserver();
    final navigatorKey = GlobalKey<NavigatorState>();
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final context = await _pumpNavigationHost(
      tester,
      observer: observer,
      navigatorKey: navigatorKey,
      scaffoldKey: scaffoldKey,
    );

    NavigationHelper.showTagInputDialog(context);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2024-Jan-02');
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.byType(MemoriesOnDay), findsOneWidget);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    NavigationHelper.showTagInputDialog(context);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'keyword');
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchResultsPage), findsOneWidget);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    NavigationHelper.showTagInputDialog(context, replacePage: true);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2024-1-2');
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.byType(MemoriesOnDay), findsOneWidget);
    expect(observer.replacementCount, greaterThanOrEqualTo(1));
  });

  testWidgets('Find trims the query and ignores a blank one', (tester) async {
    final context = await _pumpNavigationHost(
      tester,
      observer: _RecordingObserver(),
      navigatorKey: GlobalKey<NavigatorState>(),
      scaffoldKey: GlobalKey<ScaffoldState>(),
    );

    NavigationHelper.showTagInputDialog(context);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.text('Find Notes'), findsNothing);
    expect(find.byType(SearchResultsPage), findsNothing);

    NavigationHelper.showTagInputDialog(context);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), ' keyword ');
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SearchResultsPage>(find.byType(SearchResultsPage)).query,
      'keyword',
    );
  });

  testWidgets('Find and Jump dialogs remain dismissible from the scrim',
      (tester) async {
    final observer = _RecordingObserver();
    final navigatorKey = GlobalKey<NavigatorState>();
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final context = await _pumpNavigationHost(
      tester,
      observer: observer,
      navigatorKey: navigatorKey,
      scaffoldKey: scaffoldKey,
    );

    var dialog = NavigationHelper.showJumpToNoteDialog(context);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(1, 1));
    await dialog;
    await tester.pumpAndSettle();
    expect(find.text('Jump to Note'), findsNothing);

    dialog = NavigationHelper.showTagInputDialog(context);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(1, 1));
    await dialog;
    await tester.pumpAndSettle();
    expect(find.text('Find Notes'), findsNothing);
  });

  testWidgets('Jump handles integer, invalid, empty, cancel, and Enter',
      (tester) async {
    final observer = _RecordingObserver();
    final navigatorKey = GlobalKey<NavigatorState>();
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final context = await _pumpNavigationHost(
      tester,
      observer: observer,
      navigatorKey: navigatorKey,
      scaffoldKey: scaffoldKey,
    );

    var dialog = NavigationHelper.showJumpToNoteDialog(context);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.tap(find.text('Go'));
    await dialog;
    await tester.pumpAndSettle();
    expect(find.byType(NoteDetail), findsNothing);

    dialog = NavigationHelper.showJumpToNoteDialog(context);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go'));
    await dialog;
    await tester.pumpAndSettle();
    expect(find.byType(NoteDetail), findsNothing);

    dialog = NavigationHelper.showJumpToNoteDialog(context);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await dialog;
    await tester.pumpAndSettle();
    expect(find.byType(NoteDetail), findsNothing);

    dialog = NavigationHelper.showJumpToNoteDialog(context);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '42');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await dialog;
    await tester.pumpAndSettle();
    expect(find.byType(NoteDetail), findsOneWidget);
    expect(observer.pushCount, greaterThanOrEqualTo(2));
  });

  testWidgets('Tag Cloud closes and routes ordinary and @ tags',
      (tester) async {
    final observer = _RecordingObserver();
    final navigatorKey = GlobalKey<NavigatorState>();
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final context = await _pumpNavigationHost(
      tester,
      observer: observer,
      navigatorKey: navigatorKey,
      scaffoldKey: scaffoldKey,
    );

    NavigationHelper.showTagDiagram(context, {'work': 1});
    await tester.pumpAndSettle();
    expect(find.text('Tag Cloud'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Tag Cloud'), findsNothing);

    NavigationHelper.showTagDiagram(
      context,
      {'work': 1},
      myNotesOnly: false,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('work'));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (widget) => widget is TagNotes && !widget.myNotesOnly,
      ),
      findsOneWidget,
    );

    Navigator.of(context, rootNavigator: true).pop();
    await tester.pumpAndSettle();
    var navigation =
        NavigationHelper.onTagTap(context, _navigationNote(), '@42');
    await tester.pumpAndSettle();
    expect(find.byType(NoteDetail), findsOneWidget);
    navigatorKey.currentState!.pop();
    await navigation;
    await tester.pumpAndSettle();

    navigation = NavigationHelper.onTagTap(context, _navigationNote(), 'work');
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (widget) => widget is TagNotes && widget.myNotesOnly,
      ),
      findsOneWidget,
    );
    navigatorKey.currentState!.pop();
    await navigation;
    expect(observer.pushCount, greaterThanOrEqualTo(3));
  });

  testWidgets('Tag Cloud bounds long content and keeps short dialogs compact',
      (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 760);

    final observer = _RecordingObserver();
    final navigatorKey = GlobalKey<NavigatorState>();
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final context = await _pumpNavigationHost(
      tester,
      observer: observer,
      navigatorKey: navigatorKey,
      scaffoldKey: scaffoldKey,
    );

    final shortDialog = showDialog<void>(
      context: context,
      builder: (dialogContext) => HappyDialog(
        title: 'Short',
        content: const Text('Short content'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final shortSurfaceFinder = find.ancestor(
      of: find.text('Short content'),
      matching: find.byType(Material),
    );
    expect(tester.getSize(shortSurfaceFinder).height, lessThan(400));
    await tester.tap(find.text('Close'));
    await shortDialog;
    await tester.pumpAndSettle();

    final tags = <String, int>{
      for (var index = 0; index < 300; index++) 'tag-$index': index + 1,
    };
    NavigationHelper.showTagDiagram(context, tags);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final closeRect = tester.getRect(find.text('Close'));
    expect(closeRect.top, greaterThanOrEqualTo(0));
    expect(closeRect.bottom, lessThanOrEqualTo(760));

    final scrollableFinder = find.descendant(
      of: find.byType(HappyDialog),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('tag-299'),
      200,
      scrollable: scrollableFinder,
    );
    expect(
      tester.state<ScrollableState>(scrollableFinder).position.pixels,
      greaterThan(0),
    );
    final scrollRect = tester.getRect(find.byType(SingleChildScrollView));
    final lastTagRect = tester.getRect(find.text('tag-299'));
    expect(lastTagRect.top, greaterThanOrEqualTo(scrollRect.top));
    expect(lastTagRect.bottom, lessThanOrEqualTo(scrollRect.bottom));

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Tag Cloud'), findsNothing);
  });

  Future<void> expectAppBarActions(
    WidgetTester tester,
    Widget screen, {
    bool expectPrivateTagNotes = false,
  }) async {
    await tester.pumpWidget(_harness(screen));
    await tester.pumpAndSettle();
    final title = find.byType(TappableAppBarTitle);
    expect(title, findsOneWidget);

    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(find.text('Find Notes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.longPress(title);
    await tester.pumpAndSettle();
    expect(find.text('Tag Cloud'), findsOneWidget);

    if (expectPrivateTagNotes) {
      await tester.tap(find.text('work'));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (widget) => widget is TagNotes && !widget.myNotesOnly,
        ),
        findsOneWidget,
      );
    }
  }

  testWidgets('Home AppBar title preserves Find and Tag Cloud gestures',
      (tester) async {
    await expectAppBarActions(tester, const HomePage());
  });

  testWidgets('TagNotes AppBar title preserves gestures and note scope',
      (tester) async {
    await expectAppBarActions(
      tester,
      const TagNotes(tag: 'work', myNotesOnly: false),
      expectPrivateTagNotes: true,
    );
  });

  testWidgets(
      'SearchResults AppBar title preserves Find and Tag Cloud gestures',
      (tester) async {
    await expectAppBarActions(
      tester,
      const SearchResultsPage(query: 'keyword'),
    );
  });
}
