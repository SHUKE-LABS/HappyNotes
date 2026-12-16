import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_markdown_selectionarea/flutter_markdown.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/screens/components/markdown_body_here.dart';
import 'package:happy_notes/screens/components/note_edit.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/components/note_list/note_list_item.dart';
import 'package:happy_notes/screens/components/note_view.dart';
import 'package:happy_notes/screens/components/shared_fab.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';

Note _note({required bool isPrivate, required String content}) {
  return Note(
    id: isPrivate ? 1 : 2,
    userId: 1,
    content: content,
    isPrivate: isPrivate,
    isLong: false,
    isMarkdown: false,
    createdAt: 1700000000,
    tags: const [],
  );
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: HappyTheme.light(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
}

Future<void> _resetDependencies() async {
  await GetIt.instance.reset();
  di.init();
}

TextSpan? _spanWithText(InlineSpan span, String text) {
  if (span is! TextSpan) {
    return null;
  }
  if (span.text == text) {
    return span;
  }
  for (final child in span.children ?? const <InlineSpan>[]) {
    final match = _spanWithText(child, text);
    if (match != null) {
      return match;
    }
  }
  return null;
}

TextSpan _markdownSpan(WidgetTester tester, String text) {
  for (final widget in tester.widgetList<Text>(find.byType(Text))) {
    final span = widget.textSpan;
    if (span != null) {
      final match = _spanWithText(span, text);
      if (match != null) {
        return match;
      }
    }
  }
  fail('Markdown span not found: $text');
}

class _PrivacyNotesService extends NotesService {
  final Note? note;

  _PrivacyNotesService([this.note]);

  @override
  Future<Note> get(int noteId) async => note!;

  @override
  Future<NotesResult> getLinkedNotes(int noteId) async {
    return NotesResult(<Note>[], 0);
  }
}

void main() {
  const colors = HappyColors.light;

  testWidgets('list content uses muted private and ink public tokens',
      (tester) async {
    final privateNote = _note(isPrivate: true, content: 'private note');
    await _pump(
      tester,
      NoteListItem(
        note: privateNote,
        callbacks: const ListItemCallbacks<Note>(),
        config: const ListItemConfig(),
      ),
    );
    expect(tester.widget<Text>(find.text('private note')).style?.color,
        colors.muted);
    expect(find.byIcon(Icons.lock), findsOneWidget);
    expect(tester.widget<Icon>(find.byIcon(Icons.lock)).color,
        colors.privateAccent);

    final publicNote = _note(isPrivate: false, content: 'public note');
    await _pump(
      tester,
      NoteListItem(
        note: publicNote,
        callbacks: const ListItemCallbacks<Note>(),
        config: const ListItemConfig(),
      ),
    );
    expect(
        tester.widget<Text>(find.text('public note')).style?.color, colors.ink);
    expect(find.byIcon(Icons.lock), findsNothing);
  });

  testWidgets('privacy swipe actions use private/public tokens',
      (tester) async {
    final privateNote = _note(isPrivate: true, content: 'private note');
    await _pump(
      tester,
      NoteListItem(
        note: privateNote,
        callbacks: ListItemCallbacks<Note>(onDelete: (_) {}),
        config: const ListItemConfig(enableDismiss: true),
      ),
    );
    await tester.drag(find.byType(Slidable), const Offset(-300, 0));
    await tester.pumpAndSettle();
    final privateAction = tester.widget<SlidableAction>(find.byWidgetPredicate(
      (widget) => widget is SlidableAction && widget.icon == Icons.lock_open,
    ));
    expect(privateAction.backgroundColor, colors.accent);
    expect(privateAction.icon, Icons.lock_open);

    final publicNote = _note(isPrivate: false, content: 'public note');
    await _pump(
      tester,
      NoteListItem(
        note: publicNote,
        callbacks: ListItemCallbacks<Note>(onDelete: (_) {}),
        config: const ListItemConfig(enableDismiss: true),
      ),
    );
    await tester.drag(find.byType(Slidable), const Offset(-300, 0));
    await tester.pumpAndSettle();
    final publicAction = tester.widget<SlidableAction>(find.byWidgetPredicate(
      (widget) => widget is SlidableAction && widget.icon == Icons.lock,
    ));
    expect(publicAction.backgroundColor, colors.privateAccent);
    expect(publicAction.icon, Icons.lock);
  });

  testWidgets('markdown body uses the private/public text tokens',
      (tester) async {
    await _pump(
        tester, const MarkdownBodyHere(data: 'private', isPrivate: true));
    final privateMarkdown =
        tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    expect(privateMarkdown.styleSheet?.p?.color, colors.muted);

    await _pump(
        tester, const MarkdownBodyHere(data: 'public', isPrivate: false));
    final publicMarkdown =
        tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    expect(publicMarkdown.styleSheet?.p?.color, colors.ink);
  });

  testWidgets('markdown body preserves semantic text styles', (tester) async {
    await _pump(
      tester,
      const MarkdownBodyHere(
        data: '## H2\n\n### H3\n\n**bold** *italic*',
      ),
    );

    final h2 = _markdownSpan(tester, 'H2');
    final h3 = _markdownSpan(tester, 'H3');
    final bold = _markdownSpan(tester, 'bold');
    final italic = _markdownSpan(tester, 'italic');
    final bodyFontSize = HappyTheme.light().textTheme.bodyLarge!.fontSize!;

    expect(h2.style?.fontSize, greaterThan(bodyFontSize));
    expect(h3.style?.fontSize, greaterThanOrEqualTo(bodyFontSize));
    expect(
      h3.style?.fontWeight?.index,
      greaterThanOrEqualTo(FontWeight.w500.index),
    );
    expect(bold.style?.fontWeight, FontWeight.w700);
    expect(italic.style?.fontStyle, FontStyle.italic);
    expect(h2.style?.color, colors.ink);
  });

  testWidgets('shared FAB uses distinct private/public badge colors and icons',
      (tester) async {
    await _pump(tester, const SharedFab(icon: Icons.edit, isPrivate: true));
    expect(tester.getSize(find.byType(SharedFab)), const Size(50, 50));
    expect(
      tester.getSize(find.byType(FloatingActionButton)),
      const Size(50, 50),
    );
    final privateBadge =
        tester.widgetList<Container>(find.byType(Container)).firstWhere(
              (container) =>
                  container.decoration is BoxDecoration &&
                  (container.decoration! as BoxDecoration).shape ==
                      BoxShape.circle &&
                  (container.decoration! as BoxDecoration).border != null,
            );
    final privateDecoration = privateBadge.decoration! as BoxDecoration;
    expect(
        (privateDecoration.border! as Border).top.color, colors.privateAccent);
    expect(find.byIcon(Icons.lock), findsOneWidget);

    await _pump(tester, const SharedFab(icon: Icons.edit));
    final publicBadge =
        tester.widgetList<Container>(find.byType(Container)).firstWhere(
              (container) =>
                  container.decoration is BoxDecoration &&
                  (container.decoration! as BoxDecoration).shape ==
                      BoxShape.circle &&
                  (container.decoration! as BoxDecoration).border != null,
            );
    final publicDecoration = publicBadge.decoration! as BoxDecoration;
    expect((publicDecoration.border! as Border).top.color, colors.accent);
    expect(find.byIcon(Icons.public), findsOneWidget);
  });

  testWidgets('shared FAB badge passes taps through and supports mini size',
      (tester) async {
    var tapCount = 0;
    await _pump(
      tester,
      SharedFab(
        icon: Icons.add,
        onPressed: () => tapCount++,
      ),
    );
    expect(tester.getSize(find.byType(SharedFab)), const Size(50, 50));
    await tester.tapAt(tester.getCenter(find.byIcon(Icons.public)));
    expect(tapCount, 1);

    await _pump(
      tester,
      SharedFab(
        icon: Icons.add,
        mini: true,
        onPressed: () {},
      ),
    );
    expect(tester.getSize(find.byType(SharedFab)), const Size(40, 40));
    expect(
      tester.getSize(find.byType(FloatingActionButton)),
      const Size(40, 40),
    );
  });

  testWidgets('editor uses private/public backgrounds, borders, and locks',
      (tester) async {
    await _resetDependencies();
    final privateModel = NoteModel(isPrivate: true);
    await _pump(
      tester,
      ChangeNotifierProvider<NoteModel>.value(
        value: privateModel,
        child: NoteEdit(onSubmit: () {}),
      ),
    );
    final privateEditor =
        tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
    expect(
        (privateEditor.decoration! as BoxDecoration).color, colors.privateSoft);
    expect(tester.widget<Icon>(find.byIcon(Icons.lock)).color,
        colors.privateAccent);
    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-editor')));
    await tester.pump(const Duration(milliseconds: 200));
    final privateFocusedEditor =
        tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
    final privateBorder =
        (privateFocusedEditor.decoration! as BoxDecoration).border! as Border;
    expect(privateBorder.top.color, colors.privateAccent);

    await tester.pumpWidget(const SizedBox());
    privateModel.dispose();

    final publicModel = NoteModel(isPrivate: false);
    await _pump(
      tester,
      ChangeNotifierProvider<NoteModel>.value(
        value: publicModel,
        child: NoteEdit(onSubmit: () {}),
      ),
    );
    final publicEditor =
        tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
    expect((publicEditor.decoration! as BoxDecoration).color, colors.surface);
    expect(
        tester.widget<Icon>(find.byIcon(Icons.lock_open)).color, colors.muted);
    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-editor')));
    await tester.pump(const Duration(milliseconds: 200));
    final publicFocusedEditor =
        tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
    final publicBorder =
        (publicFocusedEditor.decoration! as BoxDecoration).border! as Border;
    expect(publicBorder.top.color, colors.accent);
    publicModel.dispose();
  });

  testWidgets('detail view uses private/public body tokens', (tester) async {
    final privateNote = _note(isPrivate: true, content: 'private detail');
    final privateModel = NoteModel(isPrivate: true);
    await _pump(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NoteModel>.value(value: privateModel),
          ChangeNotifierProvider<LinkedNotesProvider>(
            create: (_) => LinkedNotesProvider(_PrivacyNotesService()),
          ),
        ],
        child: NoteView(note: privateNote),
      ),
    );
    expect(tester.widget<Text>(find.text('private detail')).style?.color,
        colors.muted);

    final publicNote = _note(isPrivate: false, content: 'public detail');
    final publicModel = NoteModel(isPrivate: false);
    await _pump(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NoteModel>.value(value: publicModel),
          ChangeNotifierProvider<LinkedNotesProvider>(
            create: (_) => LinkedNotesProvider(_PrivacyNotesService()),
          ),
        ],
        child: NoteView(note: publicNote),
      ),
    );
    expect(tester.widget<Text>(find.text('public detail')).style?.color,
        colors.ink);
    privateModel.dispose();
    publicModel.dispose();
  });

  testWidgets('private new-note title uses readable ink and privacy signals',
      (tester) async {
    await _resetDependencies();
    await _pump(tester, const NewNote(isPrivate: true));
    await tester.pump();
    final privateTitle = tester
        .widgetList<Text>(find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(Text),
        ))
        .single;
    expect(privateTitle.style?.color, colors.ink);
    expect(find.text('Private note'), findsOneWidget);
    expect(find.byIcon(Icons.lock), findsOneWidget);
  });

  testWidgets('public new-note title uses readable ink and public signal',
      (tester) async {
    await _resetDependencies();
    await _pump(tester, const NewNote(isPrivate: false));
    await tester.pump();
    final publicTitle = tester
        .widgetList<Text>(find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(Text),
        ))
        .single;
    expect(publicTitle.style?.color, colors.ink);
    expect(find.text('Public note'), findsOneWidget);
  });

  testWidgets('private detail title uses private accent token', (tester) async {
    await _resetDependencies();
    final privateNote = _note(isPrivate: true, content: 'private detail');
    final privateService = _PrivacyNotesService(privateNote);
    await _pump(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => NotesProvider(privateService),
          ),
          ChangeNotifierProvider(
            create: (_) => LinkedNotesProvider(privateService),
          ),
        ],
        child: NoteDetail(
          note: privateNote,
          enterEditing: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final privateTitle = tester.widget<Text>(find.descendant(
      of: find.byType(AppBar),
      matching: find.text('Private'),
    ));
    expect(privateTitle.style?.color, colors.privateAccent);
  });

  testWidgets('public detail title uses public accent token', (tester) async {
    await _resetDependencies();
    final publicNote = _note(isPrivate: false, content: 'public detail');
    final publicService = _PrivacyNotesService(publicNote);
    await _pump(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => NotesProvider(publicService),
          ),
          ChangeNotifierProvider(
            create: (_) => LinkedNotesProvider(publicService),
          ),
        ],
        child: NoteDetail(
          note: publicNote,
          enterEditing: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final publicTitle = tester.widget<Text>(find.descendant(
      of: find.byType(AppBar),
      matching: find.text('Public'),
    ));
    expect(publicTitle.style?.color, colors.accent);
  });
}
