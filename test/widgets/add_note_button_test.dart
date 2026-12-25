import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/note_tag_api.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/models/tag_count.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/floating_pagination.dart';
import 'package:happy_notes/screens/components/memory_list.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/components/note_list/note_list_item.dart';
import 'package:happy_notes/screens/components/pagination_controls.dart';
import 'package:happy_notes/screens/components/shared_fab.dart';
import 'package:happy_notes/screens/components/tag_cloud.dart';
import 'package:happy_notes/screens/home_page/home_page.dart';
import 'package:happy_notes/screens/memories/memories.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/screens/search/search_tab.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/screens/tags/my_tags_page.dart';
import 'package:happy_notes/screens/trash_bin/trash_bin_page.dart';
import 'package:happy_notes/services/note_tag_service.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/utils/popup_route_observer.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/fake_list_server.dart';
import '../test_helpers/fake_notes_server.dart';
import '../test_helpers/seq_logger_setup.dart';

const _phone = Size(320, 568);
const _en = Locale('en');
const _zh = Locale('zh');
final _labels = {
  _en: ['New Note', 'Add Memory', 'Add Comment'],
  _zh: ['新笔记', '添加回忆', '添加评论'],
};

final _day = DateTime(2026, 12, 5);
final _openNote = fakeNote(500);

class _Server extends FakeListServer {
  _Server()
      : super({
          'work': [for (var id = 101; id <= 125; id++) fakeNote(id)],
          '20261205': [for (var id = 201; id <= 212; id++) fakeNote(id)],
          // One note a day, so that each has its own card.
          'memories': [
            for (var id = 301; id <= 312; id++) fakeNote(id, createdAt: fakeBaseTime + id * 86400),
          ],
          'open': [_openNote, _openNote.copyWith(id: 501, isPrivate: true)],
        }) {
    notes.addAll([for (var id = 1; id <= 25; id++) fakeNote(id)]);
    trash.addAll([for (var id = 401; id <= 410; id++) fakeNote(id)]);
  }

  @override
  Future<NotesResult> getLinkedNotes(int noteId) async =>
      NotesResult([for (var id = 601; id <= 612; id++) fakeNote(id)], 12);
}

class _TagService extends NoteTagService {
  _TagService() : super(noteTagApi: NoteTagApi());

  @override
  Future<List<TagCount>> getMyTagCloud() async =>
      [for (var i = 1; i <= 90; i++) TagCount(tag: 'topic$i', count: i)];
}

class _PageCase {
  const _PageCase(
    this.name,
    this.build,
    this.label, {
    this.lastItem,
    this.paged = false,
    this.date,
    this.initialTag,
    this.isPrivate,
  });

  final String name;
  final Widget Function() build;

  /// The index in [_labels].
  final int label;
  final Finder Function()? lastItem;
  final bool paged;

  /// What the button passes to the composer. The privacy is null when it
  /// follows the setting.
  final DateTime? date;
  final String? initialTag;
  final bool? isPrivate;
}

Finder _lastNote() => find.byType(NoteListItem).last;

final _pages = [
  _PageCase('Home', () => const HomePage(), 0, lastItem: _lastNote, paged: true),
  _PageCase('Memories', () => const Memories(), 0, lastItem: () => find.byType(MemoryPostcard).last),
  _PageCase('Search', () => const SearchTab(), 0),
  _PageCase('Search results', () => const SearchResultsPage(query: 'work'), 0, lastItem: _lastNote, paged: true),
  _PageCase('Tag notes', () => const TagNotes(tag: 'work', myNotesOnly: true), 0,
      lastItem: _lastNote, paged: true, initialTag: 'work'),
  _PageCase('Tags', () => const MyTagsPage(), 0,
      lastItem: () => find.descendant(of: find.byType(TagCloud), matching: find.byType(Text)).last),
  _PageCase('Day view', () => MemoriesOnDay(date: _day), 1, lastItem: _lastNote, date: _day, isPrivate: true),
  _PageCase('Note detail', () => NoteDetail(note: _openNote), 2,
      lastItem: _lastNote, initialTag: '@500', isPrivate: false),
];

final _button = find.byType(FloatingActionButton);
final _badge = find.descendant(
  of: find.byType(SharedFab),
  matching: find.byWidgetPredicate((widget) =>
      widget is Container &&
      widget.decoration is BoxDecoration &&
      (widget.decoration! as BoxDecoration).shape == BoxShape.circle),
);

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    loader.addFont(File('assets/fonts/$file').readAsBytes().then(ByteData.sublistView));
  }
  await loader.load();
}

Widget _app(Widget home, {Locale locale = _en, ThemeData? theme, List<NavigatorObserver> observers = const []}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: theme ?? HappyTheme.light(),
    navigatorObservers: observers,
    home: home,
  );
}

void _setView(WidgetTester tester, {Size size = _phone, double textScale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Shows a real page with every provider on the fake server.
Future<void> _pumpPage(
  WidgetTester tester,
  Widget page, {
  Size size = _phone,
  double textScale = 1,
  Locale locale = _en,
  ThemeData? theme,
}) async {
  _setView(tester, size: size, textScale: textScale);
  final server = _Server();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<NotesProvider>(create: (_) => NotesProvider(server)),
        ChangeNotifierProvider<SearchProvider>(create: (_) => SearchProvider(server)),
        ChangeNotifierProvider<TagNotesProvider>(create: (_) => TagNotesProvider(server)),
        ChangeNotifierProvider<MemoriesProvider>(create: (_) => MemoriesProvider(server)),
        ChangeNotifierProvider<TrashProvider>(create: (_) => TrashProvider(server)),
        ChangeNotifierProvider<LinkedNotesProvider>(create: (_) => LinkedNotesProvider(server)),
      ],
      child: _app(page, locale: locale, theme: theme, observers: [UserSession.routeObserver]),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollToEnd(WidgetTester tester) async {
  final scrollable = find.byWidgetPredicate(
    (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down,
  );
  // A lazy list learns its full length while it scrolls.
  for (var i = 0; i < 5; i++) {
    final position = tester.state<ScrollableState>(scrollable.first).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
  }
}

Future<void> _tapButton(WidgetTester tester) async {
  await tester.tap(_button);
  // The detail page waits for a possible double tap.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

List<double> _opacitiesAboveButton(WidgetTester tester) => tester
    .widgetList<Opacity>(find.ancestor(of: _button, matching: find.byType(Opacity)))
    .map((widget) => widget.opacity)
    .toList();

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
    await _loadFont('Nunito', ['Nunito-Regular.ttf', 'Nunito-Bold.ttf', 'Nunito-ExtraBold.ttf']);
    await _loadFont('Baloo 2', ['Baloo2-ExtraBold.ttf']);
    await _loadFont('Space Mono', ['SpaceMono-Regular.ttf', 'SpaceMono-Bold.ttf']);
  });

  setUp(() async {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppConfig.setConfigValue(AppConstants.pageSize, '10');
    AppConfig.setConfigValue(AppConstants.privateNoteOnlyIsEnabled, '1');
    UserSession().id = fakeUserId;
    await GetIt.instance.reset();
    di.init();
    GetIt.instance.unregister<NoteTagService>();
    GetIt.instance.registerSingleton<NoteTagService>(_TagService());
  });

  tearDown(() async {
    UserSession().id = null;
    AppConfig.clearConfigOverrides();
    await GetIt.instance.reset();
  });

  for (final page in _pages) {
    group(page.name, () {
      for (final locale in [_en, _zh]) {
        testWidgets('shows a labelled + that fits 320 px in $locale', (tester) async {
          for (final textScale in [1.0, 1.5]) {
            await _pumpPage(tester, page.build(), locale: locale, textScale: textScale);

            expect(tester.takeException(), isNull);
            expect(find.descendant(of: _button, matching: find.text(_labels[locale]![page.label])), findsOneWidget);
            expect(find.descendant(of: _button, matching: find.byIcon(Icons.add)), findsOneWidget);
            final button = tester.getRect(_button);
            final margin = page.name == 'Note detail' ? 32 : 16;
            expect(button.left, greaterThanOrEqualTo(16));
            expect(button.right, 320 - margin);
            expect(button.bottom, 568 - margin);

            if (page.paged) {
              final controls = find.descendant(of: find.byType(FloatingPagination), matching: find.byType(InkWell));
              expect(controls, findsNWidgets(3));
              for (var i = 0; i < 3; i++) {
                expect(tester.getRect(controls.at(i)).overlaps(button), isFalse);
              }
            }
            await tester.pumpWidget(const SizedBox());
          }
        });
      }

      if (page.lastItem != null) {
        testWidgets('scrolls the last item clear of the button', (tester) async {
          for (final textScale in [1.0, 1.5]) {
            await _pumpPage(tester, page.build(), textScale: textScale);
            await _scrollToEnd(tester);

            expect(tester.getRect(page.lastItem!()).bottom, lessThan(tester.getRect(_button).top));
            await tester.pumpWidget(const SizedBox());
          }
        });
      }

      if (page.paged) {
        testWidgets('stays above the pagination bar of a wide screen', (tester) async {
          await _pumpPage(tester, page.build(), size: const Size(600, 700));

          final bar = tester.getRect(find.byType(PaginationControls));
          expect(bar.height, PaginationControls.height);
          expect(tester.getRect(_button).bottom, lessThanOrEqualTo(bar.top));
          await _scrollToEnd(tester);
          expect(tester.getRect(page.lastItem!()).bottom, lessThan(tester.getRect(_button).top));
        });
      }

      testWidgets('opens the same composer as before', (tester) async {
        for (final setting in [true, false]) {
          AppConfig.setConfigValue(AppConstants.privateNoteOnlyIsEnabled, setting ? '1' : '0');
          await _pumpPage(tester, page.build());
          final isPrivate = page.isPrivate ?? setting;
          expect(find.descendant(of: _button, matching: find.byIcon(isPrivate ? Icons.lock : Icons.public)),
              findsOneWidget);

          await _tapButton(tester);

          final composer = tester.widget<NewNote>(find.byType(NewNote));
          expect(composer.isPrivate, isPrivate);
          expect(composer.date, page.date);
          expect(composer.initialTag, page.initialTag);
          await tester.pumpWidget(const SizedBox());
        }
      });
    });
  }

  testWidgets('a comment on a private note is private', (tester) async {
    await _pumpPage(tester, NoteDetail(note: _openNote.copyWith(id: 501, isPrivate: true)));
    await _tapButton(tester);

    final composer = tester.widget<NewNote>(find.byType(NewNote));
    expect(composer.isPrivate, isTrue);
    expect(composer.initialTag, '@501');
  });

  testWidgets('Home keeps the key of its button', (tester) async {
    await _pumpPage(tester, const HomePage());
    expect(
      find.descendant(of: find.byKey(const ValueKey<String>('e2e-new-note-entry')), matching: _button),
      findsOneWidget,
    );
  });

  testWidgets('Trash has no button and no space for one', (tester) async {
    await _pumpPage(tester, const TrashBinPage());
    expect(_button, findsNothing);
    await _scrollToEnd(tester);
    expect(tester.getRect(_lastNote()).bottom, tester.getRect(find.byType(NoteList)).bottom);
  });

  for (final brightness in Brightness.values) {
    testWidgets('is drawn at 85 % once in ${brightness.name} mode', (tester) async {
      final theme = brightness == Brightness.light ? HappyTheme.light() : HappyTheme.dark();
      await tester.pumpWidget(_app(
        const Scaffold(floatingActionButton: SharedFab(icon: Icons.add, label: 'New Note')),
        theme: theme,
      ));
      expect(_opacitiesAboveButton(tester), [0.85]);

      await tester.pumpWidget(const SizedBox());
      await _pumpPage(tester, NoteDetail(note: _openNote), theme: theme);
      expect(_opacitiesAboveButton(tester), [0.85]);
    });
  }

  for (final locale in [_en, _zh]) {
    testWidgets('the privacy badge is clear of the label in $locale', (tester) async {
      for (final label in _labels[locale]!) {
        for (final textScale in [1.0, 1.5]) {
          for (final isPrivate in [true, false]) {
            _setView(tester, textScale: textScale);
            await tester.pumpWidget(_app(
              Scaffold(floatingActionButton: SharedFab(icon: Icons.add, label: label, isPrivate: isPrivate)),
              locale: locale,
            ));
            await tester.pumpAndSettle();

            final badge = tester.getRect(_badge);
            final button = tester.getRect(_button);
            expect(find.byIcon(isPrivate ? Icons.lock : Icons.public), findsOneWidget);
            expect(badge.right, lessThan(tester.getRect(find.text(label)).left));
            expect(button.contains(badge.topLeft) && button.contains(badge.bottomRight), isTrue);
          }
        }
      }
    });
  }

  testWidgets('a pill hides and ignores taps while a popup is open', (tester) async {
    final observer = PopupRouteObserver();
    addTearDown(observer.reset);
    var taps = 0;
    await tester.pumpWidget(_app(
      Scaffold(
        floatingActionButton: SharedFab(
          icon: Icons.add,
          label: 'New Note',
          popupObserver: observer,
          onPressed: () => taps++,
        ),
      ),
      observers: [observer],
    ));
    // The badge must not take the tap either.
    await tester.tapAt(tester.getCenter(_badge));
    expect(taps, 1);

    final context = tester.element(find.byType(SharedFab));
    showDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (_) => const Text('popup'),
    );
    await tester.pumpAndSettle();

    final visibility = find.descendant(of: find.byType(SharedFab), matching: find.byType(AnimatedOpacity));
    expect(tester.widget<AnimatedOpacity>(visibility).opacity, 0);
    expect(_button.hitTestable(), findsNothing);

    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(visibility).opacity, 1);
    await tester.tap(_button);
    expect(taps, 2);
  });
}
