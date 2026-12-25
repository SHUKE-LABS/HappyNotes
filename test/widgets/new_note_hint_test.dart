import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/home_page/home_page.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/screens/new_note/new_note_hint.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/fake_list_server.dart';
import '../test_helpers/fake_notes_server.dart';
import '../test_helpers/seq_logger_setup.dart';

const _en = Locale('en');
const _zh = Locale('zh');
const _memoryKey = 'hideAddMemoryHint';
const _commentKey = 'hideCommentHint';

final _today = DateTime(2026, 12, 10, 9);
final _banner = find.byType(NewNoteHintBanner);
final _editor = find.byKey(const ValueKey<String>('e2e-note-editor'));
final _save = find.byKey(const ValueKey<String>('e2e-note-save'));

Widget _dayView(int day) => MemoriesOnDay(date: DateTime(2026, 12, day), now: () => _today);
Widget _detail() => NoteDetail(note: fakeNote(500));

final _texts = {
  _en: {
    _memoryKey: 'This note will be saved on 05-Dec-2026, not today. You choose the hour when you save.',
    _commentKey:
        'This is a new note for today. @500 at the start links it to the note you were reading, so keep it in the text.',
  },
  _zh: {
    _memoryKey: '这条笔记会记在 2026年12月5日，而不是今天。保存时可选择几点。',
    _commentKey: '这是一条写在今天的新笔记。开头的 @500 把它和刚才那条笔记连在一起，请保留。',
  },
};
final _gotIt = {_en: 'Got it', _zh: '知道了'};

final _pages = <String, Widget Function()>{_memoryKey: () => _dayView(5), _commentKey: _detail};

class _Server extends FakeListServer {
  _Server()
      : super({
          'work': [fakeNote(1)],
          '@500': [fakeNote(1)],
          'open': [fakeNote(500)],
        });

  @override
  Future<NotesResult> getLinkedNotes(int noteId) async => NotesResult([], 0);
}

late _Server _server;

/// Opens the composer with the add-note button of [page].
Future<void> _open(WidgetTester tester, Widget page, {Locale locale = _en}) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<NotesProvider>(create: (_) => NotesProvider(_server)),
        ChangeNotifierProvider<TagNotesProvider>(create: (_) => TagNotesProvider(_server)),
        ChangeNotifierProvider<MemoriesProvider>(create: (_) => MemoriesProvider(_server)),
        ChangeNotifierProvider<LinkedNotesProvider>(create: (_) => LinkedNotesProvider(_server)),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: HappyTheme.light(),
        navigatorObservers: [UserSession.routeObserver],
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byType(FloatingActionButton));
  // The detail page waits for a possible double tap.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  expect(find.byType(NewNote), findsOneWidget);
}

/// Drops the preferences held in memory, so that they are read back as after
/// an app restart.
void _restart() => SharedPreferences.resetStatic();

Future<Set<String>> _hintKeys() async =>
    (await SharedPreferences.getInstance()).getKeys().intersection({_memoryKey, _commentKey});

EditableTextState _editorState(WidgetTester tester) =>
    tester.state<EditableTextState>(find.descendant(of: _editor, matching: find.byType(EditableText)));

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
    // The text wraps as in the app only with its own font.
    final loader = FontLoader('Nunito');
    for (final weight in ['Regular', 'Bold', 'ExtraBold']) {
      loader.addFont(File('assets/fonts/Nunito-$weight.ttf').readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  });

  setUp(() async {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    UserSession().id = fakeUserId;
    await GetIt.instance.reset();
    di.init();
    _server = _Server();
  });

  tearDown(() async {
    UserSession().id = null;
    await GetIt.instance.reset();
  });

  for (final MapEntry(key: hintKey, value: page) in _pages.entries) {
    group(hintKey, () {
      for (final locale in [_en, _zh]) {
        testWidgets('explains the composer in $locale', (tester) async {
          await _open(tester, page(), locale: locale);

          expect(_banner, findsOneWidget);
          expect(find.text(_texts[locale]![hintKey]!), findsOneWidget);
          expect(find.text(_gotIt[locale]!), findsOneWidget);
        });

        testWidgets('leaves three lines of text above the keyboard of a small phone in $locale', (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 20);
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _open(tester, page(), locale: locale);
          tester.view.viewInsets = const FakeViewPadding(bottom: 253);
          // The field is as tall as its text until it fills the room it has.
          await tester.enterText(_editor, 'line\n' * 20);

          for (final textScale in [1.5, 1.0]) {
            tester.platformDispatcher.textScaleFactorTestValue = textScale;
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(_banner, findsOneWidget);
            final editor = _editorState(tester).renderEditable;
            expect(editor.size.height, greaterThanOrEqualTo(3 * editor.preferredLineHeight));
          }

          // At normal text size, the whole hint can be read without scrolling.
          final banner = tester.getRect(_banner);
          final text = tester.getRect(find.text(_texts[locale]![hintKey]!));
          expect(text.top, greaterThanOrEqualTo(banner.top));
          expect(text.bottom, lessThanOrEqualTo(banner.bottom));

          await tester.tap(find.text(_gotIt[locale]!));
          await tester.pumpAndSettle();
          expect(_banner, findsNothing);
        });
      }

      testWidgets('is gone for good after "Got it", and only this one', (tester) async {
        await _open(tester, page());
        await tester.tap(find.text('Got it'));
        await tester.pump();
        expect(_banner, findsNothing);
        await tester.pumpAndSettle();
        expect(await _hintKeys(), {hintKey});

        _restart();
        await _open(tester, page());
        expect(_banner, findsNothing);

        final other = _pages.keys.singleWhere((key) => key != hintKey);
        await _open(tester, _pages[other]!());
        expect(find.text(_texts[_en]![other]!), findsOneWidget);
      });

      testWidgets('returns after leaving or saving without "Got it"', (tester) async {
        await _open(tester, page());
        await tester.tap(find.byTooltip('Back').last);
        await tester.pumpAndSettle();
        expect(find.byType(NewNote), findsNothing);

        await _open(tester, page());
        expect(_banner, findsOneWidget);
        await _saveNote(tester, dated: hintKey == _memoryKey);

        await _open(tester, page());
        expect(_banner, findsOneWidget);
        expect(await _hintKeys(), isEmpty);
      });

      testWidgets('keeps the focus, the keyboard and the text', (tester) async {
        await _open(tester, page());
        expect(_banner, findsOneWidget);
        expect(_editorState(tester).widget.focusNode.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.enterText(_editor, 'typed');
        final editor = _editorState(tester);

        await tester.tap(find.text(_texts[_en]![hintKey]!));
        await tester.pumpAndSettle();
        expect(editor.widget.focusNode.hasFocus, isTrue);
        tester.testTextInput.log.clear();
        await tester.tap(find.text('Got it'));
        await tester.pumpAndSettle();

        expect(_banner, findsNothing);
        expect(_editorState(tester), same(editor));
        expect(editor.widget.focusNode.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.testTextInput.log.map((call) => call.method), isNot(contains('TextInput.hide')));
        expect(editor.textEditingValue.text, 'typed');
      }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.linux}));

      testWidgets('stays away when its preference cannot be read', (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{hintKey: 'not a bool'});
        await _open(tester, page());

        expect(tester.takeException(), isNull);
        expect(_banner, findsNothing);
        await _saveNote(tester, dated: hintKey == _memoryKey);
      });
    });
  }

  testWidgets('a future day has the hint too', (tester) async {
    await _open(tester, _dayView(11));
    expect(find.textContaining('11-Dec-2026, not today'), findsOneWidget);
  });

  final others = <String, Widget Function()>{
    'Add Memory on today': () => _dayView(10),
    'a new note from Home': () => const HomePage(),
    'a new note from a tag': () => const TagNotes(tag: 'work', myNotesOnly: true),
    'a new note from a note link tag': () => const TagNotes(tag: '@500', myNotesOnly: true),
  };
  for (final MapEntry(key: name, value: page) in others.entries) {
    testWidgets('$name shows no hint and uses up neither', (tester) async {
      await _open(tester, page());

      expect(_banner, findsNothing);
      expect(tester.widget<NewNote>(find.byType(NewNote)).hint, isNull);
      expect(await _hintKeys(), isEmpty);
    });
  }
}

Future<void> _saveNote(WidgetTester tester, {required bool dated}) async {
  final before = _server.notes.length;
  await tester.enterText(_editor, 'saved text');
  await tester.pump();
  await tester.tap(_save);
  if (dated) {
    // The save button spins behind the hour picker, so this never settles.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('09'));
  }
  await tester.pumpAndSettle();
  expect(_server.notes.length, before + 1);
  expect(_server.notes.last.content, 'saved text');
  expect(find.byType(NewNote), findsNothing);
}
