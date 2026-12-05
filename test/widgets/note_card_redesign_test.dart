import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/screens/components/note_number_pill.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/components/note_list/note_list_item.dart';
import 'package:happy_notes/screens/components/tag_widget.dart';
import 'package:happy_notes/screens/components/tappable_app_bar_title.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/utils/util.dart';

Note _note({
  int id = 42,
  bool isPrivate = false,
  bool isLong = false,
  bool isMarkdown = false,
  List<String> tags = const [],
}) {
  return Note(
    id: id,
    userId: 1,
    content: isMarkdown ? '**Markdown note**' : 'Note body',
    isPrivate: isPrivate,
    isLong: isLong,
    isMarkdown: isMarkdown,
    createdAt: 1700000000,
    tags: tags,
  );
}

Widget _app(Widget child) {
  return MaterialApp(
    theme: HappyTheme.light(),
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('note number pill renders the id and pressed ring',
      (tester) async {
    await tester.pumpWidget(_app(const NoteNumberPill(noteId: 42)));

    expect(find.text('#42'), findsOneWidget);
    final idle =
        tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
    final idleDecoration = idle.decoration! as BoxDecoration;
    expect(idleDecoration.color, HappyColors.light.accentSoft);
    expect(idleDecoration.border, isNull);

    await tester.pumpWidget(
      _app(const NoteNumberPill(noteId: 42, pressed: true)),
    );
    final pressed =
        tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
    final pressedDecoration = pressed.decoration! as BoxDecoration;
    expect(pressedDecoration.border, isNotNull);
  });

  testWidgets('note row keeps its key, card surface, private pill and tags',
      (tester) async {
    await tester.pumpWidget(
      _app(
        NoteListItem(
          note: _note(isPrivate: true, tags: const ['flutter']),
          callbacks: const ListItemCallbacks<Note>(),
          config: const ListItemConfig(),
        ),
      ),
    );

    expect(find.byKey(const ValueKey<String>('e2e-note-list-item-42')),
        findsOneWidget);
    expect(find.byType(Card), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
    expect(find.byType(NoteNumberPill), findsOneWidget);
    expect(find.byType(TagWidget), findsOneWidget);
    expect(find.byType(SelectionArea), findsOneWidget);
  });

  testWidgets('body and top-row taps call their callbacks', (tester) async {
    var taps = 0;
    var doubleTaps = 0;
    await tester.pumpWidget(
      _app(
        NoteListItem(
          note: _note(),
          callbacks: ListItemCallbacks<Note>(
            onTap: (_) => taps++,
            onDoubleTap: (_) => doubleTaps++,
          ),
          config: const ListItemConfig(),
        ),
      ),
    );

    await tester.tap(find.text('Note body'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(taps, 1);

    await tester.tap(find.text('Note body'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Note body'));
    await tester.pump();
    expect(doubleTaps, 1);

    await tester.tap(find.byType(NoteNumberPill));
    await tester.pump(const Duration(milliseconds: 300));
    expect(taps, 2);
  });

  testWidgets('long press marks the number pill and opens jump dialog',
      (tester) async {
    await tester.pumpWidget(
      _app(
        NoteListItem(
          note: _note(),
          callbacks: const ListItemCallbacks<Note>(),
          config: const ListItemConfig(),
        ),
      ),
    );

    await tester.longPress(find.byType(NoteNumberPill));
    await tester.pumpAndSettle();
    expect(find.text('Jump to Note'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('tag pill and app bar marker remain tappable', (tester) async {
    var tagTaps = 0;
    await tester.pumpWidget(
      _app(TagWidget(tag: 'flutter', onTap: () => tagTaps++)),
    );
    await tester.tap(find.text('flutter'));
    expect(tagTaps, 1);

    var titleTaps = 0;
    var titleLongPresses = 0;
    await tester.pumpWidget(
      _app(
        TappableAppBarTitle(
          title: 'Notes',
          onTap: () => titleTaps++,
          onLongPress: () => titleLongPresses++,
        ),
      ),
    );
    expect(find.byIcon(Icons.touch_app), findsOneWidget);
    await tester.tap(find.text('Notes'));
    await tester.longPress(find.text('Notes'));
    expect(titleTaps, 1);
    expect(titleLongPresses, 1);
  });

  testWidgets('jump dialog uses a note prefix and numeric keyboard',
      (tester) async {
    await tester.pumpWidget(_app(const SizedBox()));
    final resultFuture = Util.showKeywordOrTagDialog(
      tester.element(find.byType(Scaffold)),
      'Jump to Note',
      'Enter note ID',
      showNotePrefix: true,
      keyboardType: TextInputType.number,
    );
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType, TextInputType.number);
    expect(field.decoration?.prefixText, '#');
    expect(find.text('Jump to Note'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '42');
    await tester.tap(find.text('Go'));
    expect(await resultFuture, {'action': 'go', 'text': '42'});
  });

  testWidgets('find dialog keeps text input and cancel remains a no-op',
      (tester) async {
    await tester.pumpWidget(_app(const SizedBox()));
    final resultFuture = Util.showKeywordOrTagDialog(
      tester.element(find.byType(Scaffold)),
      'Find Notes',
      'Enter keyword or date',
      goTooltip: 'Navigate to date or search text',
    );
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType, TextInputType.text);
    expect(field.decoration?.prefixText, isNull);
    expect(find.byTooltip('Navigate to date or search text'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    expect(await resultFuture, isNull);
  });
}
