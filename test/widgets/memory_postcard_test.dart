import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/providers/locale_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/screens/components/memory_list.dart';
import 'package:happy_notes/screens/components/memory_list_item.dart';
import 'package:happy_notes/screens/components/shared_fab.dart';
import 'package:happy_notes/screens/memories/memories.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/widgets/sparrow.dart';
import 'package:provider/provider.dart';

import '../test_helpers/fake_image_http_client.dart';
import '../test_helpers/seq_logger_setup.dart';

const _imageUrl = 'https://example.com/photo.png';
const _imageMarkdown = '![photo]($_imageUrl)';
final _now = DateTime(2026, 12, 5, 12);
final _longText = 'A long walk by the river, then tea with an old friend. ' * 8;

/// A note written [years] years before [_now].
Note _note(
  int years, {
  String content = 'A memory',
  bool isPrivate = false,
  bool isMarkdown = false,
  int? dayNoteCount,
}) {
  return Note(
    id: years,
    userId: 7,
    content: content,
    isPrivate: isPrivate,
    isLong: false,
    isMarkdown: isMarkdown,
    createdAt: DateTime(2026 - years, 12, 5, 12).millisecondsSinceEpoch ~/ 1000,
    dayNoteCount: dayNoteCount,
  );
}

class _FakeMemoriesProvider extends MemoriesProvider {
  _FakeMemoriesProvider(this._memories) : super(NotesService());

  final List<Note> _memories;

  @override
  List<Note> get memories => _memories;

  @override
  List<Note> memoriesOnDate(String dateString) => const [];

  @override
  Future<void> loadMemories() async {}

  @override
  Future<void> loadMemoriesForDate(String dateString) async {}
}

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    loader.addFont(File('assets/fonts/$file').readAsBytes().then(ByteData.sublistView));
  }
  await loader.load();
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required Size size,
  double textScale = 1,
  Locale locale = const Locale('en'),
  List<Note> notes = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final provider = _FakeMemoriesProvider(notes);
  addTearDown(provider.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider<MemoriesProvider>.value(
      value: provider,
      child: MaterialApp(
        locale: locale,
        supportedLocales: LocaleProvider.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: HappyTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpList(
  WidgetTester tester,
  List<Note> notes, {
  Size size = const Size(390, 627),
  double textScale = 1,
  Locale locale = const Locale('en'),
}) {
  return _pump(
    tester,
    Scaffold(body: MemoryList(notes: notes, now: () => _now)),
    size: size,
    textScale: textScale,
    locale: locale,
  );
}

/// Lets the image requests and the decoder finish.
Future<void> _settleImages(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

final _cards = find.byType(MemoryPostcard);

void main() {
  setUpAll(() async {
    setupSeqLoggerForTesting();
    // The default test font is much wider than the fonts of the app.
    await _loadFont('Nunito', ['Nunito-Regular.ttf', 'Nunito-Bold.ttf', 'Nunito-ExtraBold.ttf']);
    await _loadFont('Baloo 2', ['Baloo2-ExtraBold.ttf']);
    await _loadFont('Space Mono', ['SpaceMono-Regular.ttf', 'SpaceMono-Bold.ttf']);
  });

  group('density', () {
    testWidgets('five cards with three lines fit in 390x627', (tester) async {
      await _pumpList(tester, [for (var i = 1; i <= 8; i++) _note(i, content: _longText, dayNoteCount: 12)]);

      for (var i = 0; i < 5; i++) {
        final text = find.descendant(of: _cards.at(i), matching: find.textContaining('A long walk'));
        final widget = tester.widget<Text>(text);
        expect(widget.maxLines, 3);
        expect(widget.overflow, TextOverflow.ellipsis);
        expect(tester.getSize(text).height, greaterThan(14 * 1.55 * 3 - 1));
      }
      expect(tester.getTopLeft(_cards.first).dy, greaterThanOrEqualTo(0));
      expect(tester.getBottomLeft(_cards.at(4)).dy, lessThanOrEqualTo(627));
    });

    testWidgets('a one-line note gives a card of at most 80 px', (tester) async {
      await _pumpList(tester, [_note(1)]);
      expect(tester.getSize(_cards).height, lessThanOrEqualTo(80));
    });

    testWidgets('margins are 12 at the sides and 8 between cards', (tester) async {
      await _pumpList(tester, [_note(1), _note(2)]);
      final first = tester.getRect(_cards.at(0));
      expect(first.left, 12);
      expect(first.right, 390 - 12);
      expect(tester.getRect(_cards.at(1)).top - first.bottom, 8);
    });
  });

  group('layout', () {
    void expectCountAtRight(WidgetTester tester) {
      final count = tester.getRect(find.text('12 notes'));
      final card = tester.getRect(_cards.first);
      expect(count.right, moreOrLessEquals(card.right - 12, epsilon: 0.5));
    }

    testWidgets('the header is one line of 24 px with the count at the right', (tester) async {
      await _pumpList(tester, [_note(11, dayNoteCount: 12)]);

      expect(tester.getSize(find.byType(Wrap)).height, 24);
      final sparrow = tester.getRect(find.byType(Sparrow));
      final label = tester.getRect(find.text('11 years ago'));
      final date = tester.getRect(find.text('Dec 5, 2015'));
      expect(sparrow.right, lessThan(label.left));
      expect(label.right, lessThan(date.left));
      expect(date.right, lessThan(tester.getRect(find.text('12 notes')).left));
      expectCountAtRight(tester);
    });

    for (final locale in LocaleProvider.supportedLocales) {
      testWidgets('nothing overflows at width 320 with text scale 2.0 ($locale)', (tester) async {
        await withNetworkImages({_imageUrl: onePixelPng}, () async {
          await _pumpList(
            tester,
            [_note(11, content: '$_imageMarkdown\n\n$_longText', isMarkdown: true, dayNoteCount: 12)],
            size: const Size(320, 800),
            textScale: 2,
            locale: locale,
          );
          await _settleImages(tester);

          expect(tester.takeException(), isNull);
          final card = tester.getRect(_cards);
          final header = find.byType(Wrap);
          expect(tester.getSize(header).height, greaterThan(24));
          final texts = find.descendant(of: _cards, matching: find.byType(Text));
          expect(texts, findsNWidgets(4));
          for (final element in [...texts.evaluate(), ...find.byType(Sparrow).evaluate()]) {
            final rect = tester.getRect(find.byWidget(element.widget));
            expect(card.contains(rect.topLeft) && card.contains(rect.bottomRight), isTrue);
          }
          if (locale.languageCode == 'en') expectCountAtRight(tester);
        });
      });
    }

    testWidgets('width 390 has one column and width 800 has two', (tester) async {
      final notes = [_note(1, content: _longText), _note(2), _note(3)];
      await _pumpList(tester, notes);
      expect(tester.getRect(_cards.at(1)).left, tester.getRect(_cards.at(0)).left);

      await _pumpList(tester, notes, size: const Size(800, 600));
      final rects = [for (var i = 0; i < 3; i++) tester.getRect(_cards.at(i))];
      expect(rects[0].left, 12);
      expect(rects[1].left - rects[0].right, 8);
      expect(rects[1].right, 800 - 12);
      expect(rects[1].top, rects[0].top);
      expect(rects[1].height, rects[0].height);
      expect(rects[2].left, rects[0].left);
      expect(rects[2].top - rects[0].bottom, 8);
      expect(rects[2].width, rects[0].width);
    });

    for (final size in const [Size(390, 700), Size(800, 600)]) {
      testWidgets('the last card scrolls clear of the add button at ${size.width}', (tester) async {
        final notes = [for (var i = 1; i <= 16; i++) _note(i, content: _longText)];
        await _pump(tester, const Memories(), size: size, notes: notes);
        await tester.drag(find.byType(ListView), const Offset(0, -5000));
        await tester.pumpAndSettle();

        final last = tester.getRect(_cards.last);
        expect(last.bottom, lessThan(tester.getRect(find.byType(SharedFab)).top));
        expect(find.descendant(of: _cards.last, matching: find.text('Dec 5, 2010')), findsOneWidget);
      });
    }
  });

  group('image', () {
    final thumbnail = find.byType(MemoryThumbnail);

    testWidgets('shows at the right of the text', (tester) async {
      await withNetworkImages({_imageUrl: onePixelPng}, () async {
        await _pumpList(tester, [_note(1, content: '$_longText\n\n$_imageMarkdown', isMarkdown: true)]);
        await _settleImages(tester);

        final image = tester.getRect(find.descendant(of: thumbnail, matching: find.byType(ClipRRect)));
        expect(image.size, const Size(60, 60));
        expect(image.right, tester.getRect(_cards).right - 12);
        expect(tester.getRect(find.textContaining('A long walk')).right, lessThan(image.left));
      });
    });

    testWidgets('of a note without text shows alone', (tester) async {
      await withNetworkImages({_imageUrl: onePixelPng}, () async {
        await _pumpList(tester, [_note(1, content: _imageMarkdown, isMarkdown: true)]);
        await _settleImages(tester);

        expect(tester.getSize(thumbnail).height, 60);
        expect(find.descendant(of: find.byType(MemoryListItem), matching: find.byType(Text)), findsNothing);
      });
    });

    testWidgets('that fails to load gives its space to the text', (tester) async {
      await withNetworkImages({}, () async {
        await _pumpList(tester, [_note(1, content: '$_longText\n\n$_imageMarkdown', isMarkdown: true)]);
        await _settleImages(tester);
        await tester.pump();

        expect(tester.getSize(thumbnail), Size.zero);
        final item = tester.getRect(find.byType(MemoryListItem));
        final paragraph = tester.renderObject<RenderBox>(find.textContaining('A long walk'));
        expect(paragraph.constraints.maxWidth, item.width);
        expect(tester.takeException(), isNull);
      });
    });
  });

  testWidgets('a tap on the header, text or thumbnail opens the day', (tester) async {
    await withNetworkImages({_imageUrl: onePixelPng}, () async {
      final targets = [find.text('12 notes'), find.textContaining('Tea'), find.byType(MemoryThumbnail)];
      for (final target in targets) {
        await _pumpList(tester, [
          _note(3, content: 'Tea\n\n$_imageMarkdown', isMarkdown: true, dayNoteCount: 12),
        ]);
        await _settleImages(tester);
        await tester.tapAt(tester.getCenter(target));
        await tester.pumpAndSettle();

        expect(tester.widget<MemoriesOnDay>(find.byType(MemoriesOnDay)).date, DateTime(2023, 12, 5));
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    });
  });

  testWidgets('only the pill shows that a note is private', (tester) async {
    await _pumpList(tester, [_note(1, content: 'Public'), _note(2, content: 'Private', isPrivate: true)]);
    const colors = HappyColors.light;

    void expectPill(String label, Color foreground, Color background) {
      final pill = find.text(label);
      expect(tester.widget<Text>(pill).style?.color, foreground);
      final box = tester.widget<Container>(find.ancestor(of: pill, matching: find.byType(Container)).first);
      expect((box.decoration! as BoxDecoration).color, background);
    }

    expectPill('1 year ago', colors.accent, colors.accentSoft);
    expectPill('2 years ago', colors.privateAccent, colors.privateSoft);
    expect(tester.widget<Text>(find.text('Public')).style?.color, colors.ink);
    expect(tester.widget<Text>(find.text('Private')).style?.color, colors.ink);
  });
}
