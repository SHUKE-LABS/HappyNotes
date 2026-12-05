import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/markdown_body_here.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/components/note_list/note_list_item.dart';
import 'package:happy_notes/screens/components/tag_widget.dart';

void main() {
  group('NoteListItem Tests', () {
    late Note testNote;

    setUp(() {
      testNote = Note(
        id: 1,
        userId: 1,
        content: 'Test note content',
        isPrivate: false,
        isMarkdown: false,
        isLong: false,
        createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        deletedAt: null,
        user: User(
          username: 'testuser',
          email: 'test@example.com',
          gravatar: 'test-avatar',
          createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        ),
        tags: [],
      );
    });

    group('Slidable Tests', () {
      testWidgets('should use Slidable when dismiss enabled', (tester) async {
        final widget = MaterialApp(
          home: Scaffold(
            body: NoteListItem(
              note: testNote,
              callbacks: ListItemCallbacks<Note>(
                onDelete: (note) {},
              ),
              config: const ListItemConfig(enableDismiss: true),
            ),
          ),
        );

        await tester.pumpWidget(widget);

        expect(find.byType(Slidable), findsOneWidget);
      });

      testWidgets('should have correct slidable configuration', (tester) async {
        final widget = MaterialApp(
          home: Scaffold(
            body: NoteListItem(
              note: testNote,
              callbacks: ListItemCallbacks<Note>(
                onDelete: (note) {},
              ),
              config: const ListItemConfig(enableDismiss: true),
            ),
          ),
        );

        await tester.pumpWidget(widget);

        final slidable = tester.widget<Slidable>(find.byType(Slidable));
        expect(slidable.key, equals(Key(testNote.id.toString())));
        expect(slidable.endActionPane, isNotNull);
      });
    });

    group('Configuration Tests', () {
      testWidgets('should not enable gestures when enableDismiss is false',
          (tester) async {
        final widget = MaterialApp(
          home: Scaffold(
            body: NoteListItem(
              note: testNote,
              callbacks: ListItemCallbacks<Note>(
                onDelete: (note) {},
              ),
              config: const ListItemConfig(enableDismiss: false), // Disabled
            ),
          ),
        );

        await tester.pumpWidget(widget);

        // Should not find Slidable when disabled
        expect(find.byType(Slidable), findsNothing);
      });

      testWidgets('should not enable gestures when onDelete callback is null',
          (tester) async {
        final widget = MaterialApp(
          home: Scaffold(
            body: NoteListItem(
              note: testNote,
              callbacks:
                  const ListItemCallbacks<Note>(), // No onDelete callback
              config: const ListItemConfig(enableDismiss: true),
            ),
          ),
        );

        await tester.pumpWidget(widget);

        // Should not find Slidable when no delete callback
        expect(find.byType(Slidable), findsNothing);
      });
    });

    group('Integration Tests', () {
      testWidgets('should render note content correctly', (tester) async {
        final widget = MaterialApp(
          home: Scaffold(
            body: NoteListItem(
              note: testNote,
              callbacks: ListItemCallbacks<Note>(
                onTap: (note) {},
                onDelete: (note) {},
              ),
              config: const ListItemConfig(enableDismiss: true),
            ),
          ),
        );

        await tester.pumpWidget(widget);

        // Verify note content is displayed
        expect(find.text('Test note content'), findsOneWidget);
        expect(find.byType(NoteListItem), findsOneWidget);
      });
    });

    group('Redesigned row contract', () {
      testWidgets('exposes button semantics and metadata hint', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: const ListItemCallbacks<Note>(),
                config: const ListItemConfig(),
              ),
            ),
          ),
        );

        final metadata = find.byWidgetPredicate((widget) {
          if (widget is! Semantics) return false;
          return widget.properties.button == true &&
              widget.properties.hint ==
                  'Tap to view note details, long press to jump to note by ID';
        });
        expect(metadata, findsOneWidget);
      });

      testWidgets('respects date and author visibility rules', (tester) async {
        final originalUserId = UserSession().id;
        addTearDown(() => UserSession().id = originalUserId);
        UserSession().id = 99;
        testNote = Note(
          id: testNote.id,
          userId: 7,
          content: testNote.content,
          isPrivate: testNote.isPrivate,
          isLong: testNote.isLong,
          isMarkdown: testNote.isMarkdown,
          createdAt: testNote.createdAt,
          user: testNote.user,
          tags: testNote.tags,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: const ListItemCallbacks<Note>(),
                config: const ListItemConfig(
                  showDate: true,
                  showAuthor: true,
                ),
              ),
            ),
          ),
        );

        expect(find.textContaining(testNote.createdDate), findsOneWidget);
        expect(find.text('testuser'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: const ListItemCallbacks<Note>(),
                config: const ListItemConfig(),
              ),
            ),
          ),
        );

        expect(find.textContaining(testNote.createdDate), findsNothing);
        expect(find.text('testuser'), findsNothing);

        UserSession().id = 7;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: const ListItemCallbacks<Note>(),
                config: const ListItemConfig(showAuthor: true),
              ),
            ),
          ),
        );
        expect(find.text('testuser'), findsNothing);
      });

      testWidgets('marks private notes and leaves public notes unmarked',
          (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: const ListItemCallbacks<Note>(),
                config: const ListItemConfig(),
              ),
            ),
          ),
        );
        expect(find.text('Private'), findsNothing);

        testNote = Note(
          id: testNote.id,
          userId: testNote.userId,
          content: testNote.content,
          isPrivate: true,
          isLong: testNote.isLong,
          isMarkdown: testNote.isMarkdown,
          createdAt: testNote.createdAt,
          user: testNote.user,
          tags: testNote.tags,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: const ListItemCallbacks<Note>(),
                config: const ListItemConfig(),
              ),
            ),
          ),
        );
        expect(find.text('Private'), findsOneWidget);
      });

      testWidgets('renders long-note footer and markdown/plain content',
          (tester) async {
        testNote = Note(
          id: testNote.id,
          userId: testNote.userId,
          content: 'Long note',
          isPrivate: false,
          isLong: true,
          isMarkdown: false,
          createdAt: testNote.createdAt,
          tags: const [],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: const ListItemCallbacks<Note>(),
                config: const ListItemConfig(),
              ),
            ),
          ),
        );
        expect(find.text('Long note...'), findsOneWidget);
        expect(find.text('View more'), findsOneWidget);
        expect(find.byType(MarkdownBodyHere), findsNothing);

        testNote = Note(
          id: testNote.id,
          userId: testNote.userId,
          content: '**Markdown note**',
          isPrivate: false,
          isLong: false,
          isMarkdown: true,
          createdAt: testNote.createdAt,
          tags: const [],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: const ListItemCallbacks<Note>(),
                config: const ListItemConfig(),
              ),
            ),
          ),
        );
        expect(find.byType(MarkdownBodyHere), findsOneWidget);
      });

      testWidgets('routes tag taps and hides the footer over restore action',
          (tester) async {
        var tagTaps = 0;
        var noteTaps = 0;
        var restores = 0;
        testNote = Note(
          id: testNote.id,
          userId: testNote.userId,
          content: testNote.content,
          isPrivate: false,
          isLong: true,
          isMarkdown: false,
          createdAt: testNote.createdAt,
          tags: const ['flutter'],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: ListItemCallbacks<Note>(
                  onTap: (_) => noteTaps++,
                ),
                config: const ListItemConfig(),
                onTagTap: (_, tag) {
                  if (tag == 'flutter') tagTaps++;
                },
              ),
            ),
          ),
        );
        expect(find.byType(TagWidget), findsOneWidget);
        await tester.tap(find.text('View more'));
        expect(noteTaps, 1);
        await tester.tap(find.text('flutter'));
        expect(tagTaps, 1);
        expect(noteTaps, 1);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: ListItemCallbacks<Note>(
                  onRestore: (_) => restores++,
                ),
                config: const ListItemConfig(showRestoreButton: true),
                onTagTap: (_, __) => tagTaps++,
              ),
            ),
          ),
        );
        expect(find.byType(TagWidget), findsNothing);
        expect(find.text('View more'), findsNothing);
        expect(find.text('Restore'), findsNothing);

        testNote = Note(
          id: testNote.id,
          userId: testNote.userId,
          content: testNote.content,
          isPrivate: false,
          isLong: false,
          isMarkdown: false,
          createdAt: testNote.createdAt,
          deletedAt: testNote.createdAt + 1,
          tags: const [],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NoteListItem(
                note: testNote,
                callbacks: ListItemCallbacks<Note>(
                  onRestore: (_) => restores++,
                ),
                config: const ListItemConfig(showRestoreButton: true),
              ),
            ),
          ),
        );
        expect(find.text('Restore'), findsOneWidget);
        await tester.tap(find.text('Restore'));
        expect(restores, 1);
      });
    });
  });
}
