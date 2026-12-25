import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/linked_notes.dart';
import 'package:happy_notes/screens/components/note_edit.dart';
import 'package:happy_notes/screens/components/note_number_pill.dart';
import 'package:happy_notes/screens/components/note_view.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

Note _note({int id = 11, int userId = 7, String content = 'linked note'}) {
  return Note(
    id: id,
    userId: userId,
    content: content,
    isPrivate: false,
    isLong: false,
    isMarkdown: false,
    createdAt: 1700000000,
  );
}

class _LinkedStateProvider extends LinkedNotesProvider {
  _LinkedStateProvider({
    required this.notes,
    this.loading = false,
    this.error,
  }) : super(NotesService());

  final List<Note> notes;
  final bool loading;
  final String? error;

  @override
  Future<void> loadLinkedNotes(int parentNoteId) async {}

  @override
  List<Note> getLinkedNotes(int parentNoteId) => notes;

  @override
  bool isLoading(int parentNoteId) => loading;

  @override
  String? getError(int parentNoteId) => error;
}

class _NoteProvider extends NotesProvider {
  _NoteProvider(this.note) : super(NotesService());

  final Note note;

  @override
  Future<Note?> getNote(int noteId) async => note;
}

Widget _app({
  required Note parent,
  required _LinkedStateProvider linkedProvider,
  required NotesProvider notesProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<LinkedNotesProvider>.value(
        value: linkedProvider,
      ),
      ChangeNotifierProvider<NotesProvider>.value(value: notesProvider),
    ],
    child: MaterialApp(
      theme: HappyTheme.light(),
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            LinkedNotes(linkedNotes: const [], parentNote: parent),
          ],
        ),
      ),
    ),
  );
}

void main() {
  // An opened note reads its unsaved edit from the storage.
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('linked notes expose loading, error, and empty states',
      (tester) async {
    final parent = _note(id: 1, content: 'parent');
    final loading = _LinkedStateProvider(notes: const [], loading: true);
    final notesProvider = _NoteProvider(parent);
    addTearDown(loading.dispose);
    addTearDown(notesProvider.dispose);

    await tester.pumpWidget(
      _app(
        parent: parent,
        linkedProvider: loading,
        notesProvider: notesProvider,
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    final error = _LinkedStateProvider(
      notes: const [],
      error: 'network down',
    );
    addTearDown(error.dispose);
    await tester.pumpWidget(
      _app(
        parent: parent,
        linkedProvider: error,
        notesProvider: notesProvider,
      ),
    );
    await tester.pump();
    expect(find.textContaining('network down'), findsOneWidget);

    final empty = _LinkedStateProvider(notes: const []);
    addTearDown(empty.dispose);
    await tester.pumpWidget(
      _app(
        parent: parent,
        linkedProvider: empty,
        notesProvider: notesProvider,
      ),
    );
    await tester.pump();
    expect(find.text('Linked Notes'), findsNothing);
  });

  testWidgets('linked notes render a non-swipable row and owner edit routing',
      (tester) async {
    await GetIt.instance.reset();
    di.init();
    addTearDown(() => GetIt.instance.reset());

    final parent = _note(id: 1, content: 'parent');
    final ownerNote = _note(content: 'linked owner');
    final linked = _LinkedStateProvider(notes: [ownerNote]);
    final notesProvider = _NoteProvider(ownerNote);
    UserSession().id = ownerNote.userId;
    addTearDown(() {
      UserSession().id = null;
      linked.dispose();
      notesProvider.dispose();
    });

    await tester.pumpWidget(
      _app(
        parent: parent,
        linkedProvider: linked,
        notesProvider: notesProvider,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Linked Notes'), findsOneWidget);
    expect(find.byType(Slidable), findsNothing);

    await tester.tap(find.byType(NoteNumberPill));
    await tester.pumpAndSettle();
    expect(find.byType(NoteView), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('linked owner'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('linked owner'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEdit), findsOneWidget);
  });

  testWidgets('linked non-owner double tap stays in view mode', (tester) async {
    final parent = _note(id: 1, content: 'parent');
    final linkedNote = _note(userId: 8, content: 'linked visitor');
    final linked = _LinkedStateProvider(notes: [linkedNote]);
    final notesProvider = _NoteProvider(linkedNote);
    UserSession().id = 7;
    addTearDown(() {
      UserSession().id = null;
      linked.dispose();
      notesProvider.dispose();
    });

    await tester.pumpWidget(
      _app(
        parent: parent,
        linkedProvider: linked,
        notesProvider: notesProvider,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('linked visitor'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('linked visitor'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteView), findsOneWidget);
    expect(find.byType(NoteEdit), findsNothing);
  });
}
