import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/screens/components/note_edit.dart';
import 'package:happy_notes/screens/components/note_number_pill.dart';
import 'package:happy_notes/screens/components/note_view.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/screens/trash_bin/trash_bin_page.dart';
import 'package:happy_notes/services/draft_service.dart';
import 'package:happy_notes/services/note_update_coordinator.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/utils/operation_result.dart';
import 'package:happy_notes/utils/timezone_helper.dart';
import 'package:happy_notes/widgets/state_message.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/fake_notes_dio.dart';
import '../test_helpers/seq_logger_setup.dart';

class _NoopNoteUpdateCoordinator implements NoteUpdateCoordinator {
  int notifyCalls = 0;

  @override
  void notifyNoteUpdated(Note updatedNote) {
    notifyCalls++;
  }

  @override
  Future<void> notifyNoteDeleted(int noteId) async {}

  @override
  Future<void> notifyNotePrivacyChanged(int noteId, bool isPrivate) async {}

  @override
  Future<void> notifyNoteRestored() async {}
}

class _MissingNoteProvider extends NotesProvider {
  _MissingNoteProvider() : super(NotesService());

  @override
  Future<Note?> getNote(int noteId) async => null;
}

/// Each `get` waits for the test to finish it through [loads].
class _ControlledNotesService extends NotesService {
  final List<Completer<Note>> loads = [];
  final List<String> updatedContents = [];

  @override
  Future<Note> get(int noteId) {
    final load = Completer<Note>();
    loads.add(load);
    return load.future;
  }

  @override
  Future<Note?> update(
    int noteId,
    String content,
    bool isPrivate,
    bool isMarkdown, {
    required int baseVersion,
  }) async {
    updatedContents.add(content);
    return null;
  }
}

/// `update` waits for the test to finish it through [save].
class _PendingSaveNotesService extends NotesService {
  late Completer<Note?> save;
  final List<({String content, bool isPrivate, bool isMarkdown})> submitted =
      [];

  @override
  Future<Note?> update(
    int noteId,
    String content,
    bool isPrivate,
    bool isMarkdown, {
    required int baseVersion,
  }) {
    submitted
        .add((content: content, isPrivate: isPrivate, isMarkdown: isMarkdown));
    // Created here, not in setUp, so that pumping the tester runs its callbacks.
    save = Completer<Note?>();
    return save.future;
  }
}

/// Keeps one note like the server does: an update that is based on another
/// version fails with error 118, unless it changes nothing.
class _VersionedNotesService extends NotesService {
  _VersionedNotesService(this.stored);

  Note stored;
  final List<({String content, bool isPrivate, int baseVersion})> updates = [];
  final List<({String content, bool isPrivate, bool isMarkdown})> creates = [];

  /// The next updates take one of these each and run it when they arrive.
  final List<void Function()> beforeUpdates = [];

  /// The next update fails, before or after it was stored.
  bool failUpdate = false;
  bool loseUpdateResponse = false;
  bool failGet = false;
  bool failCreate = false;

  /// When set, requests of this kind wait for it.
  Completer<void>? updateGate;
  Completer<void>? createGate;

  static int versionOf(Note note) =>
      max(note.updatedAt ?? 0, note.deletedAt ?? 0);

  void change({String? content, bool? isPrivate, bool toTrash = false}) {
    final version = versionOf(stored) + 100;
    stored = stored.copyWith(
      content: content,
      isPrivate: isPrivate,
      updatedAt: toTrash ? null : version,
      deletedAt: toTrash ? version : null,
    );
  }

  @override
  Future<Note> get(int noteId) async {
    if (failGet) throw Exception('get failed');
    return stored;
  }

  @override
  Future<Note?> update(
    int noteId,
    String content,
    bool isPrivate,
    bool isMarkdown, {
    required int baseVersion,
  }) async {
    updates.add(
        (content: content, isPrivate: isPrivate, baseVersion: baseVersion));
    await updateGate?.future;
    if (beforeUpdates.isNotEmpty) beforeUpdates.removeAt(0)();
    if (failUpdate) {
      failUpdate = false;
      throw Exception('update failed');
    }
    final isChanged = content != stored.content ||
        isPrivate != stored.isPrivate ||
        isMarkdown != stored.isMarkdown;
    if (isChanged) {
      if (baseVersion != versionOf(stored)) {
        throw ApiException({
          'successful': false,
          'errorCode': 118,
          'message': 'Note has changed',
        });
      }
      change(content: content, isPrivate: isPrivate);
      stored = stored.copyWith(isMarkdown: isMarkdown);
    }
    if (loseUpdateResponse) {
      loseUpdateResponse = false;
      throw Exception('response lost');
    }
    return stored;
  }

  @override
  Future<Note> post(NoteModel noteModel) async {
    creates.add((
      content: noteModel.content,
      isPrivate: noteModel.isPrivate,
      isMarkdown: noteModel.isMarkdown,
    ));
    await createGate?.future;
    if (failCreate) throw Exception('create failed');
    return _testNote(id: 99, content: noteModel.content);
  }
}

class _FailingEditDraftService extends DraftService {
  @override
  Future<EditDraft?> loadEditDraft({
    required int userId,
    required int noteId,
  }) async =>
      throw Exception('storage unavailable');

  @override
  Future<void> saveEditDraft({
    required int userId,
    required int noteId,
    required String content,
    required bool isPrivate,
    required bool isMarkdown,
    required int baseVersion,
  }) async =>
      throw Exception('storage unavailable');

  @override
  Future<void> clearEditDraft({
    required int userId,
    required int noteId,
  }) async =>
      throw Exception('storage unavailable');
}

class _NoopLinkedNotesProvider extends LinkedNotesProvider {
  _NoopLinkedNotesProvider() : super(NotesService());

  @override
  Future<void> loadLinkedNotes(int parentNoteId) async {}
}

class _NoopTrashProvider extends TrashProvider {
  _NoopTrashProvider() : super(NotesService());

  @override
  Future<void> navigateToPage(int pageNumber) async {}
}

class _BehaviorNotesProvider extends NotesProvider {
  _BehaviorNotesProvider(
    this.loadedNote, {
    OperationResult<void>? deleteResult,
  })  : deleteResult = deleteResult ?? OperationResult.success(null),
        super(NotesService());

  final Note loadedNote;
  final OperationResult<void> deleteResult;
  int deleteCalls = 0;
  int undeleteCalls = 0;

  @override
  Future<Note?> getNote(int noteId) async => loadedNote;

  @override
  Future<OperationResult<void>> deleteNote(int noteId) async {
    deleteCalls++;
    return deleteResult;
  }

  @override
  Future<bool> undeleteNote(int noteId) async {
    undeleteCalls++;
    return true;
  }
}

class _DeferredAssetBundle extends CachingAssetBundle {
  _DeferredAssetBundle(this._data);

  final Future<ByteData> _data;

  @override
  Future<ByteData> load(String key) => _data;
}

Note _testNote({
  int id = 42,
  int? updatedAt,
  String content = 'original content',
  int? deletedAt,
  int userId = 7,
  bool isLong = false,
  bool isMarkdown = false,
}) =>
    Note(
      id: id,
      updatedAt: updatedAt,
      userId: userId,
      content: content,
      isPrivate: false,
      isLong: isLong,
      isMarkdown: isMarkdown,
      createdAt: 1700000000,
      deletedAt: deletedAt,
    );

Map<String, dynamic> _noteJson(Note note) => {
      'id': note.id,
      'userId': note.userId,
      'content': note.content,
      'isPrivate': note.isPrivate,
      'isLong': note.isLong,
      'isMarkdown': note.isMarkdown,
      'createdAt': note.createdAt,
      'updatedAt': note.updatedAt,
      'deletedAt': note.deletedAt,
    };

void main() {
  // DioClient caches the resolved Dio in a static field on first use, so the
  // same FakeNotesDio instance must be reused for every test in this file —
  // registering a fresh one per test would be silently ignored after test 1.
  final fakeDio = FakeNotesDio();
  late _NoopNoteUpdateCoordinator coordinator;

  setUp(() async {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await dotenv.load(fileName: '.env');
    await GetIt.instance.reset();
    di.init();

    GetIt.instance.registerSingleton<Dio>(fakeDio);

    coordinator = _NoopNoteUpdateCoordinator();
    GetIt.instance.registerSingleton<NoteUpdateCoordinator>(coordinator);
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  Future<void> pumpNoteDetail(
    WidgetTester tester,
    Note note, {
    Locale locale = const Locale('en'),
  }) async {
    fakeDio.getResponse = {'successful': true, 'data': _noteJson(note)};

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NotesProvider>.value(
            value: NotesProvider(GetIt.instance<NotesService>()),
          ),
          ChangeNotifierProvider<LinkedNotesProvider>(
            create: (_) => LinkedNotesProvider(GetIt.instance<NotesService>()),
          ),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home:
              NoteDetail(note: note, enterEditing: true, fromDetailPage: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpBehaviorNoteDetail(
    WidgetTester tester,
    _BehaviorNotesProvider provider,
    Note note, {
    bool enterEditing = false,
    bool fromDetailPage = false,
    TrashProvider? trashProvider,
  }) async {
    final linkedProvider = _NoopLinkedNotesProvider();
    addTearDown(linkedProvider.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NotesProvider>.value(value: provider),
          ChangeNotifierProvider<LinkedNotesProvider>.value(
            value: linkedProvider,
          ),
          if (trashProvider != null)
            ChangeNotifierProvider<TrashProvider>.value(value: trashProvider),
        ],
        child: MaterialApp(
          home: NoteDetail(
            key: UniqueKey(),
            note: note,
            enterEditing: enterEditing,
            fromDetailPage: fromDetailPage,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'save flow shows success and notifies the coordinator when update returns a note',
      (tester) async {
    final note = _testNote();
    final updated = _testNote(content: 'updated content');
    fakeDio.putResponse = {'successful': true, 'data': _noteJson(updated)};

    await pumpNoteDetail(tester, note);
    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-save')));
    await tester.pumpAndSettle();

    expect(find.text('Note successfully updated.'), findsOneWidget);
    expect(coordinator.notifyCalls, 1);
  });

  testWidgets(
      'save flow shows success without notifying the coordinator on a quiet duplicate',
      (tester) async {
    final note = _testNote();
    fakeDio.putResponse = {
      'successful': false,
      'errorCode': AppConfig.quietErrorCode
    };

    await pumpNoteDetail(tester, note);
    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-save')));
    await tester.pumpAndSettle();

    expect(find.text('Note successfully updated.'), findsOneWidget);
    expect(coordinator.notifyCalls, 0);
  });

  testWidgets('enterEditing opens the editor and shows the large note pill',
      (tester) async {
    final note = _testNote();
    await pumpNoteDetail(tester, note);

    expect(find.byType(NoteEdit), findsOneWidget);
    final pill = tester.widget<NoteNumberPill>(find.byType(NoteNumberPill));
    expect(pill.size, NoteNumberPillSize.large);
  });

  testWidgets('localizes the detail title and keeps the note ID in the pill',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final note = _testNote(isMarkdown: true);
    final titles = <Locale, String>{
      const Locale('en'): 'Public · M↓',
      const Locale('zh'): '公开 · M↓',
    };

    for (final entry in titles.entries) {
      await pumpNoteDetail(tester, note, locale: entry.key);

      final title = find.text(entry.value);
      expect(title, findsOneWidget);
      expect(find.text('#42'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(NoteNumberPill),
          matching: find.text('#42'),
        ),
        findsOneWidget,
      );

      final titleParagraph = tester.renderObject<RenderParagraph>(title);
      expect(titleParagraph.maxLines, 1);
      expect(titleParagraph.didExceedMaxLines, isFalse);
    }
  });

  testWidgets('initial load shows a spinner and reports a missing note',
      (tester) async {
    final provider = _MissingNoteProvider();
    final linkedProvider = LinkedNotesProvider(NotesService());
    addTearDown(provider.dispose);
    addTearDown(linkedProvider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NotesProvider>.value(value: provider),
          ChangeNotifierProvider<LinkedNotesProvider>.value(
            value: linkedProvider,
          ),
        ],
        child: const MaterialApp(home: NoteDetail(noteId: 42)),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Failed to load note'), findsOneWidget);
  });

  group('failed load', () {
    final fullText = 'long note text ' * 200;
    final preview = _testNote(
      content: fullText.substring(0, 1024),
      isLong: true,
    );
    final fullNote = _testNote(content: fullText, isLong: true);
    final saveButton = find.byKey(const ValueKey<String>('e2e-note-save'));

    late _ControlledNotesService service;

    setUp(() {
      service = _ControlledNotesService();
      GetIt.instance.unregister<NotesService>();
      GetIt.instance.registerSingleton<NotesService>(service);
      UserSession().id = preview.userId;
    });

    tearDown(() => UserSession().id = null);

    /// Pushes [detail] over a host page and leaves its first load running.
    Future<void> openDetail(
      WidgetTester tester,
      NoteDetail detail,
    ) async {
      final notesProvider = NotesProvider(service);
      final linkedProvider = _NoopLinkedNotesProvider();
      addTearDown(notesProvider.dispose);
      addTearDown(linkedProvider.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<NotesProvider>.value(value: notesProvider),
            ChangeNotifierProvider<LinkedNotesProvider>.value(
              value: linkedProvider,
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: Text('host page')),
          ),
        ),
      );
      unawaited(
        Navigator.of(tester.element(find.text('host page'))).push(
          MaterialPageRoute<void>(builder: (_) => detail),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    }

    Future<void> failLoad(WidgetTester tester) async {
      service.loads.last.completeError(Exception('timeout'));
      await tester.pumpAndSettle();
    }

    Future<void> tapRetry(WidgetTester tester) async {
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    }

    void expectErrorPage() {
      expect(find.byType(StateMessage), findsOneWidget);
      expect(find.text('Failed to load note'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(NoteEdit), findsNothing);
      expect(find.byType(NoteView), findsNothing);
      expect(saveButton, findsNothing);
      expect(find.byIcon(Icons.edit), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(service.updatedContents, isEmpty);
    }

    final entryModes = <String, NoteDetail>{
      'a long preview in edit mode': NoteDetail(
        note: preview,
        enterEditing: true,
      ),
      'a long preview in view mode': NoteDetail(note: preview),
      'only a note ID': const NoteDetail(noteId: 42),
    };
    for (final MapEntry(key: name, value: detail) in entryModes.entries) {
      testWidgets('shows only the error page when opened with $name',
          (tester) async {
        await openDetail(tester, detail);
        await failLoad(tester);
        expectErrorPage();
      });
    }

    testWidgets('retry reopens the editor and saves the full text',
        (tester) async {
      await openDetail(tester, NoteDetail(note: preview, enterEditing: true));
      await failLoad(tester);
      expectErrorPage();

      await tapRetry(tester);
      await failLoad(tester);
      expectErrorPage();

      await tapRetry(tester);
      service.loads.last.complete(fullNote);
      await tester.pumpAndSettle();
      expect(find.byType(StateMessage), findsNothing);
      final editor = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('e2e-note-editor')),
      );
      expect(editor.controller!.text, fullText);

      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      expect(service.updatedContents, [fullText]);
    });

    testWidgets('retry continues in view mode when opened to view',
        (tester) async {
      await openDetail(tester, NoteDetail(note: preview));
      await failLoad(tester);
      await tapRetry(tester);
      service.loads.last.complete(fullNote);
      await tester.pumpAndSettle();

      expect(find.byType(StateMessage), findsNothing);
      expect(find.byType(NoteEdit), findsNothing);
      expect(
        tester.widget<NoteView>(find.byType(NoteView)).note.content,
        fullText,
      );
    });

    testWidgets('back closes the error page without a dialog', (tester) async {
      await openDetail(tester, NoteDetail(note: preview, enterEditing: true));
      await failLoad(tester);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsNothing);
      expect(find.byType(NoteDetail), findsNothing);
      expect(find.text('host page'), findsOneWidget);
    });

    for (final duringRetry in [false, true]) {
      for (final succeeds in [false, true]) {
        testWidgets(
            'leaving during ${duringRetry ? 'a retry' : 'the first load'} is '
            'safe when it ${succeeds ? 'succeeds' : 'fails'}', (tester) async {
          await openDetail(
            tester,
            NoteDetail(note: preview, enterEditing: true),
          );
          if (duringRetry) {
            await failLoad(tester);
            await tapRetry(tester);
          }

          await tester.binding.handlePopRoute();
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.byType(NoteDetail), findsNothing);

          if (succeeds) {
            service.loads.last.complete(fullNote);
          } else {
            service.loads.last.completeError(Exception('timeout'));
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('host page'), findsOneWidget);
        });
      }
    }
  });

  testWidgets('deleted notes show the deleted notice', (tester) async {
    final note = _testNote(deletedAt: 1700000100);
    final provider = _BehaviorNotesProvider(note);
    addTearDown(provider.dispose);

    await pumpBehaviorNoteDetail(tester, provider, note);
    expect(find.text('You are viewing a deleted note'), findsOneWidget);
  });

  testWidgets('owner edit controls and double-tap editing are owner-only',
      (tester) async {
    final ownerNote = _testNote();
    final ownerProvider = _BehaviorNotesProvider(ownerNote);
    UserSession().id = ownerNote.userId;
    addTearDown(() => UserSession().id = null);
    addTearDown(ownerProvider.dispose);

    await pumpBehaviorNoteDetail(tester, ownerProvider, ownerNote);
    expect(find.byIcon(Icons.edit), findsOneWidget);
    await tester.tap(find.text(ownerNote.content));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text(ownerNote.content));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEdit), findsOneWidget);

    final visitorNote = _testNote(userId: 8);
    final visitorProvider = _BehaviorNotesProvider(visitorNote);
    addTearDown(visitorProvider.dispose);
    await pumpBehaviorNoteDetail(tester, visitorProvider, visitorNote);
    expect(find.byIcon(Icons.edit), findsNothing);
    await tester.tap(find.text(visitorNote.content));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text(visitorNote.content));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEdit), findsNothing);
    expect(find.byType(NoteView), findsOneWidget);
  });

  testWidgets('owner delete popup confirms and delegates to the provider',
      (tester) async {
    final note = _testNote();
    final provider = _BehaviorNotesProvider(note);
    UserSession().id = note.userId;
    addTearDown(() => UserSession().id = null);
    addTearDown(provider.dispose);

    await pumpBehaviorNoteDetail(tester, provider, note);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete note'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(provider.deleteCalls, 1);
  });

  testWidgets('owner undelete popup confirms and delegates to the provider',
      (tester) async {
    final note = _testNote(deletedAt: 1700000100);
    final provider = _BehaviorNotesProvider(note);
    UserSession().id = note.userId;
    addTearDown(() => UserSession().id = null);
    addTearDown(provider.dispose);

    await pumpBehaviorNoteDetail(tester, provider, note);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undelete note'));
    await tester.pumpAndSettle();
    expect(find.text('Undelete note'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(provider.undeleteCalls, 1);
  });

  testWidgets('owner popup opens the trash bin', (tester) async {
    final note = _testNote();
    final provider = _BehaviorNotesProvider(note);
    final trashProvider = _NoopTrashProvider();
    UserSession().id = note.userId;
    addTearDown(() => UserSession().id = null);
    addTearDown(provider.dispose);
    addTearDown(trashProvider.dispose);

    await pumpBehaviorNoteDetail(
      tester,
      provider,
      note,
      trashProvider: trashProvider,
    );
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trash Bin'));
    await tester.pumpAndSettle();
    expect(find.byType(TrashBinPage), findsOneWidget);
  });

  testWidgets('back guard only asks when editing content changed',
      (tester) async {
    final note = _testNote();
    final provider = _BehaviorNotesProvider(note);
    final linkedProvider = _NoopLinkedNotesProvider();
    addTearDown(provider.dispose);
    addTearDown(linkedProvider.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NotesProvider>.value(value: provider),
          ChangeNotifierProvider<LinkedNotesProvider>.value(
            value: linkedProvider,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SizedBox()),
        ),
      ),
    );
    final host = tester.element(find.byType(Scaffold));
    unawaited(Navigator.of(host).push(
      MaterialPageRoute(
        builder: (_) => NoteDetail(
          note: note,
          enterEditing: true,
          fromDetailPage: true,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('e2e-note-editor')),
      'changed before leaving',
    );

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(NoteEdit), findsOneWidget);
  });

  group('back guard compares with the last fetched or saved values', () {
    final editor = find.byKey(const ValueKey<String>('e2e-note-editor'));
    final saveButton = find.byKey(const ValueKey<String>('e2e-note-save'));
    final privacyButton =
        find.byKey(const ValueKey<String>('e2e-note-privacy'));
    final markdownButton = find.text('M↓');

    setUp(() => UserSession().id = 7);

    tearDown(() {
      UserSession().id = null;
      fakeDio.putError = null;
    });

    /// Pushes the page, already editing [fetched], over a host page.
    Future<_BehaviorNotesProvider> openEditor(
      WidgetTester tester,
      Note fetched, {
      bool fromDetailPage = true,
    }) async {
      final provider = _BehaviorNotesProvider(fetched);
      final linkedProvider = _NoopLinkedNotesProvider();
      addTearDown(provider.dispose);
      addTearDown(linkedProvider.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<NotesProvider>.value(value: provider),
            ChangeNotifierProvider<LinkedNotesProvider>.value(
              value: linkedProvider,
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: Text('host page'))),
        ),
      );
      unawaited(
        Navigator.of(tester.element(find.text('host page'))).push(
          MaterialPageRoute<void>(
            builder: (_) => NoteDetail(
              note: fetched,
              enterEditing: true,
              fromDetailPage: fromDetailPage,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(editor, findsOneWidget);
      return provider;
    }

    /// Saves [content]; the server answers with [response].
    Future<void> save(
      WidgetTester tester,
      String content, {
      required Note response,
    }) async {
      fakeDio.putResponse = {'successful': true, 'data': _noteJson(response)};
      await tester.enterText(editor, content);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      expect(find.byType(NoteEdit), findsNothing);
    }

    Future<void> reopenEditor(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();
      expect(editor, findsOneWidget);
    }

    Future<void> tapAndSettle(WidgetTester tester, Finder button) async {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    Future<void> expectBackAsks(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      expect(find.byType(NoteDetail), findsOneWidget);
    }

    Future<void> expectBackCloses(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsNothing);
      expect(find.byType(NoteDetail), findsNothing);
      expect(find.text('host page'), findsOneWidget);
    }

    testWidgets('asks when a saved edit is changed back to the fetched text',
        (tester) async {
      await openEditor(tester, _testNote(content: 'A'));
      await save(tester, 'B', response: _testNote(content: 'B'));
      await reopenEditor(tester);
      await tester.enterText(editor, 'A');

      await expectBackAsks(tester);
    });

    testWidgets('closes when nothing changed after a save', (tester) async {
      await openEditor(tester, _testNote(content: 'A'));
      await save(tester, 'B', response: _testNote(content: 'B'));
      await reopenEditor(tester);

      await expectBackCloses(tester);
    });

    testWidgets('uses the submitted settings when the server returns others',
        (tester) async {
      await openEditor(tester, _testNote(content: 'A'));
      await save(
        tester,
        'B',
        response: _testNote(content: 'B', isMarkdown: true),
      );
      await reopenEditor(tester);
      // The title shows the editor's settings: still public without Markdown.
      expect(find.text('Public'), findsOneWidget);

      await expectBackCloses(tester);
    });

    for (final MapEntry(key: name, value: button) in {
      'private': privacyButton,
      'Markdown': markdownButton,
    }.entries) {
      testWidgets('asks when only the $name setting changed', (tester) async {
        await openEditor(tester, _testNote());
        await tapAndSettle(tester, button);

        await expectBackAsks(tester);
      });

      testWidgets('closes when the $name setting was changed and set back',
          (tester) async {
        await openEditor(tester, _testNote());
        final title = find.text('Public');
        expect(title, findsOneWidget);
        await tapAndSettle(tester, button);
        expect(title, findsNothing);
        await tapAndSettle(tester, button);
        expect(title, findsOneWidget);

        await expectBackCloses(tester);
      });
    }

    testWidgets('asks after a failed save', (tester) async {
      await openEditor(tester, _testNote(content: 'A'));
      fakeDio.putError = Exception('timeout');
      await tester.enterText(editor, 'B');
      await tapAndSettle(tester, saveButton);
      expect(editor, findsOneWidget);

      await expectBackAsks(tester);
    });

    for (final fromDetailPage in [true, false]) {
      group(
          'while a save runs, opened from '
          '${fromDetailPage ? 'the detail page' : 'a list'}', () {
        final successMessage = find.text('Note successfully updated.');
        final savedNote = _testNote(content: 'B');

        late _PendingSaveNotesService service;

        setUp(() {
          service = _PendingSaveNotesService();
          GetIt.instance.unregister<NotesService>();
          GetIt.instance.registerSingleton<NotesService>(service);
        });

        /// Lets animations end. The save button may show an endless spinner,
        /// so `pumpAndSettle` cannot be used before the save finishes.
        Future<void> pumpAnimations(WidgetTester tester) async {
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        }

        /// Changes A to B, taps Save and leaves the request running.
        Future<_BehaviorNotesProvider> startSave(WidgetTester tester) async {
          final provider = await openEditor(
            tester,
            _testNote(content: 'A'),
            fromDetailPage: fromDetailPage,
          );
          await tester.enterText(editor, 'B');
          await tester.tap(saveButton);
          await tester.pump();
          return provider;
        }

        /// Presses Back and confirms; the exit animation has just started.
        Future<void> confirmLeaving(WidgetTester tester) async {
          await tester.binding.handlePopRoute();
          await pumpAnimations(tester);
          expect(find.text('Unsaved changes'), findsOneWidget);
          await tester.tap(find.text('Yes'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.byType(NoteDetail), findsOneWidget);
        }

        testWidgets('keeps text typed after Save', (tester) async {
          await startSave(tester);
          await tester.enterText(editor, 'C');
          service.save.complete(savedNote);
          await tester.pumpAndSettle();

          expect(tester.widget<TextField>(editor).controller!.text, 'C');
          expect(successMessage, findsOneWidget);
          expect(coordinator.notifyCalls, 1);
          await expectBackAsks(tester);
        });

        testWidgets('keeps a Markdown switch made after Save', (tester) async {
          await startSave(tester);
          await tester.tap(markdownButton);
          await tester.pump();
          service.save.complete(savedNote);
          await tester.pumpAndSettle();

          expect(editor, findsOneWidget);
          expect(find.text('Public · M↓'), findsOneWidget);
          await expectBackAsks(tester);
        });

        testWidgets('finishes as usual without a later edit', (tester) async {
          await startSave(tester);
          service.save.complete(savedNote);
          await tester.pumpAndSettle();

          expect(editor, findsNothing);
          expect(successMessage, findsOneWidget);
          expect(coordinator.notifyCalls, 1);
          expect(
            find.byType(NoteView),
            fromDetailPage ? findsOneWidget : findsNothing,
          );
          expect(
            find.text('host page'),
            fromDetailPage ? findsNothing : findsOneWidget,
          );
        });

        for (final duringExit in [true, false]) {
          for (final succeeds in [true, false]) {
            testWidgets(
                'leaving is safe when the save '
                '${succeeds ? 'succeeds' : 'fails'} '
                '${duringExit ? 'during' : 'after'} the exit animation',
                (tester) async {
              await startSave(tester);
              await confirmLeaving(tester);
              if (!duringExit) {
                await pumpAnimations(tester);
                expect(find.byType(NoteDetail), findsNothing);
              }

              if (succeeds) {
                service.save.complete(savedNote);
              } else {
                service.save.completeError(Exception('timeout'));
              }
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull);
              expect(find.byType(NoteDetail), findsNothing);
              expect(find.text('host page'), findsOneWidget);
              expect(coordinator.notifyCalls, succeeds ? 1 : 0);
            });
          }
        }

        testWidgets('does not answer an open delete dialog', (tester) async {
          final provider = await startSave(tester);
          await tester.tap(find.byType(PopupMenuButton<String>));
          await pumpAnimations(tester);
          await tester.tap(find.text('Delete'));
          await pumpAnimations(tester);
          expect(find.text('Delete note'), findsOneWidget);

          service.save.complete(savedNote);
          await tester.pumpAndSettle();
          expect(find.text('Delete note'), findsOneWidget);
          expect(provider.deleteCalls, 0);

          await tapAndSettle(tester, find.text('Cancel'));
          expect(find.byType(NoteDetail), findsOneWidget);
          await expectBackCloses(tester);
        });
      });
    }
  });

  group('unsaved edit', () {
    final editor = find.byKey(const ValueKey<String>('e2e-note-editor'));
    final saveButton = find.byKey(const ValueKey<String>('e2e-note-save'));
    final privacyButton =
        find.byKey(const ValueKey<String>('e2e-note-privacy'));
    final markdownButton = find.text('M↓');
    final restoredMessage = find.text('Draft restored from just now');
    final changedMessage = find.text('Draft restored from just now. '
        'The note was changed after this edit began.');
    final loaded = _testNote(content: 'A', updatedAt: 100);

    late _PendingSaveNotesService service;

    setUp(() {
      service = _PendingSaveNotesService();
      GetIt.instance.unregister<NotesService>();
      GetIt.instance.registerSingleton<NotesService>(service);
      UserSession().id = 7;
    });

    tearDown(() => UserSession().id = null);

    Future<Set<String>> storedKeys() async =>
        (await SharedPreferences.getInstance()).getKeys();

    Future<EditDraft?> storedEdit({int noteId = 42}) =>
        GetIt.instance<DraftService>().loadEditDraft(userId: 7, noteId: noteId);

    /// Lets animations end and a message disappear. The save button may show an
    /// endless spinner, so `pumpAndSettle` cannot be used while a save runs.
    Future<void> pumpAnimations(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    /// Replaces the whole app, so an earlier page is disposed without Back.
    Future<_BehaviorNotesProvider> open(
      WidgetTester tester,
      Note note, {
      bool enterEditing = true,
      OperationResult<void>? deleteResult,
    }) async {
      final provider = _BehaviorNotesProvider(note, deleteResult: deleteResult);
      addTearDown(provider.dispose);
      await pumpBehaviorNoteDetail(
        tester,
        provider,
        note,
        enterEditing: enterEditing,
        fromDetailPage: true,
      );
      return provider;
    }

    Future<void> closeApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      expect(find.byType(NoteDetail), findsNothing);
    }

    /// Opens [loaded], types [content] and closes the app.
    Future<void> leaveEdit(WidgetTester tester, String content) async {
      await open(tester, loaded);
      await tester.enterText(editor, content);
      await tester.pumpAndSettle();
      await closeApp(tester);
    }

    Future<void> tapAndSettle(WidgetTester tester, Finder button) async {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    Future<void> answerLeaveDialog(WidgetTester tester, String answer) async {
      await tester.binding.handlePopRoute();
      await pumpAnimations(tester);
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.text(answer));
      await pumpAnimations(tester);
    }

    Future<void> confirmDelete(WidgetTester tester) async {
      await tapAndSettle(tester, find.byType(PopupMenuButton<String>));
      await tapAndSettle(tester, find.text('Delete'));
      await tapAndSettle(tester, find.text('Yes'));
    }

    String editorText(WidgetTester tester) =>
        tester.widget<TextField>(editor).controller!.text;

    final edits = <String,
        ({
      Future<void> Function(WidgetTester) make,
      ({String content, bool isPrivate, bool isMarkdown}) result,
    })>{
      'text': (
        make: (tester) => tester.enterText(editor, 'B'),
        result: (content: 'B', isPrivate: false, isMarkdown: false),
      ),
      'private setting': (
        make: (tester) => tester.tap(privacyButton),
        result: (content: 'A', isPrivate: true, isMarkdown: false),
      ),
      'Markdown setting': (
        make: (tester) => tester.tap(markdownButton),
        result: (content: 'A', isPrivate: false, isMarkdown: true),
      ),
    };
    for (final MapEntry(key: name, value: edit) in edits.entries) {
      for (final enterEditing in [true, false]) {
        for (final changedSince in [false, true]) {
          testWidgets(
              'of the $name is restored in '
              '${enterEditing ? 'edit' : 'view'} mode'
              '${changedSince ? ' after the note was changed' : ''}',
              (tester) async {
            await open(tester, loaded);
            await edit.make(tester);
            await tester.pumpAndSettle();
            await closeApp(tester);

            await open(
              tester,
              changedSince
                  ? _testNote(content: 'server text', updatedAt: 200)
                  : loaded,
              enterEditing: enterEditing,
            );
            expect(editorText(tester), edit.result.content);
            expect(restoredMessage, changedSince ? findsNothing : findsOne);
            expect(changedMessage, changedSince ? findsOne : findsNothing);

            // The message covers the save button.
            await tester.pump(const Duration(seconds: 5));
            await tester.pumpAndSettle();
            await tester.tap(saveButton);
            await tester.pump();
            expect(service.submitted, [edit.result]);
            service.save.complete(null);
            await tester.pumpAndSettle();
            expect(await storedKeys(), isEmpty);
          });
        }
      }
    }

    testWidgets('that is restored still asks on Back', (tester) async {
      await leaveEdit(tester, 'B');
      await open(tester, loaded);

      await answerLeaveDialog(tester, 'Cancel');
      expect(editorText(tester), 'B');
      expect((await storedEdit())?.content, 'B');
    });

    testWidgets('is reported as outdated after the note was deleted elsewhere',
        (tester) async {
      await leaveEdit(tester, 'B');
      await open(
          tester, _testNote(content: 'A', updatedAt: 100, deletedAt: 200));

      expect(editorText(tester), 'B');
      expect(changedMessage, findsOneWidget);
    });

    testWidgets('keeps its base version when it is continued', (tester) async {
      final changed = _testNote(content: 'server text', updatedAt: 200);
      await leaveEdit(tester, 'B');
      await open(tester, changed);
      await tester.enterText(editor, 'C');
      await tester.pumpAndSettle();
      await closeApp(tester);

      await open(tester, changed);
      expect(editorText(tester), 'C');
      expect(changedMessage, findsOneWidget);
    });

    for (final enterEditing in [true, false]) {
      testWidgets(
          'is not stored by opening the editor in '
          '${enterEditing ? 'edit' : 'view'} mode', (tester) async {
        await open(tester, loaded, enterEditing: enterEditing);
        if (!enterEditing) await tapAndSettle(tester, find.byIcon(Icons.edit));
        expect(editorText(tester), 'A');
        expect(await storedKeys(), isEmpty);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(await storedKeys(), isEmpty);
      });
    }

    testWidgets('is not stored by reopening the editor after a save',
        (tester) async {
      await open(tester, loaded);
      await tester.enterText(editor, 'B ');
      await tester.tap(saveButton);
      await tester.pump();
      // The server may answer with other text than was submitted.
      service.save.complete(_testNote(content: 'B', updatedAt: 200));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tapAndSettle(tester, find.byIcon(Icons.edit));
      expect(editor, findsOneWidget);
      expect(await storedKeys(), isEmpty);
    });

    testWidgets('is removed when the saved text is typed again',
        (tester) async {
      await open(tester, loaded);
      await tester.enterText(editor, 'B');
      await tester.pumpAndSettle();
      expect((await storedEdit())?.content, 'B');

      await tester.enterText(editor, 'A');
      await tester.pumpAndSettle();
      expect(await storedKeys(), isEmpty);
    });

    testWidgets('is removed on load when the note already has it',
        (tester) async {
      await leaveEdit(tester, 'B');
      await open(tester, _testNote(content: 'B', updatedAt: 200),
          enterEditing: false);

      expect(find.byType(NoteView), findsOneWidget);
      expect(restoredMessage, findsNothing);
      expect(changedMessage, findsNothing);
      expect(await storedKeys(), isEmpty);
    });

    testWidgets('is removed by a save and kept by a failed one',
        (tester) async {
      await open(tester, loaded);
      await tester.enterText(editor, 'B');
      await tester.tap(saveButton);
      await tester.pump();
      service.save.completeError(Exception('timeout'));
      await tester.pumpAndSettle();
      expect((await storedEdit())?.content, 'B');

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pump();
      service.save.complete(_testNote(content: 'B', updatedAt: 200));
      await tester.pumpAndSettle();
      expect(await storedKeys(), isEmpty);
    });

    testWidgets('is removed by a confirmed leave and kept by a cancelled one',
        (tester) async {
      await open(tester, loaded);
      await tester.enterText(editor, 'B');

      await answerLeaveDialog(tester, 'Cancel');
      expect((await storedEdit())?.content, 'B');

      await answerLeaveDialog(tester, 'Yes');
      expect(await storedKeys(), isEmpty);
    });

    for (final succeeds in [true, false]) {
      testWidgets('is ${succeeds ? 'removed by a' : 'kept by a failed'} delete',
          (tester) async {
        final provider = await open(
          tester,
          loaded,
          deleteResult: succeeds ? null : OperationResult.error('no network'),
        );
        await tester.enterText(editor, 'B');
        await confirmDelete(tester);

        expect(provider.deleteCalls, 1);
        expect((await storedEdit())?.content, succeeds ? isNull : 'B');
      });
    }

    testWidgets('typed while a save runs is stored on the saved version',
        (tester) async {
      final saved = _testNote(content: 'B', updatedAt: 200);
      await open(tester, loaded);
      await tester.enterText(editor, 'B');
      await tester.tap(saveButton);
      await tester.pump();
      await tester.enterText(editor, 'C');
      service.save.complete(saved);
      await tester.pumpAndSettle();
      expect((await storedEdit())?.content, 'C');
      expect((await storedEdit())?.baseVersion, 200);
      await closeApp(tester);

      await open(tester, saved);
      expect(editorText(tester), 'C');
      expect(restoredMessage, findsOneWidget);
    });

    testWidgets('typed back to the old text while a save runs is stored',
        (tester) async {
      await open(tester, loaded);
      await tester.enterText(editor, 'B');
      await tester.tap(saveButton);
      await tester.pump();
      await tester.enterText(editor, 'A');
      service.save.complete(_testNote(content: 'B', updatedAt: 200));
      await tester.pumpAndSettle();

      expect((await storedEdit())?.content, 'A');
    });

    testWidgets('given up while a save runs is not stored by that save',
        (tester) async {
      await open(tester, loaded);
      await tester.enterText(editor, 'B');
      await tester.tap(saveButton);
      await tester.pump();
      await tester.enterText(editor, 'C');
      await answerLeaveDialog(tester, 'Yes');
      service.save.complete(_testNote(content: 'B', updatedAt: 200));
      await tester.pumpAndSettle();

      expect(await storedKeys(), isEmpty);
    });

    testWidgets('is removed by a save that ends after the page was closed',
        (tester) async {
      await open(tester, loaded);
      await tester.enterText(editor, 'B');
      await tester.tap(saveButton);
      await tester.pump();
      await closeApp(tester);
      UserSession().id = null;
      service.save.complete(_testNote(content: 'B', updatedAt: 200));
      await tester.pumpAndSettle();

      expect(await storedKeys(), isEmpty);
    });

    testWidgets('of two notes is kept apart', (tester) async {
      final other = _testNote(id: 43, content: 'A', updatedAt: 100);
      await leaveEdit(tester, 'edit of 42');
      await open(tester, other);
      expect(editorText(tester), 'A');
      expect(restoredMessage, findsNothing);
      await tester.enterText(editor, 'edit of 43');
      await tester.pumpAndSettle();
      await closeApp(tester);

      await open(tester, loaded);
      expect(editorText(tester), 'edit of 42');
      await open(tester, other);
      expect(editorText(tester), 'edit of 43');
    });

    testWidgets('is shown to its author only', (tester) async {
      await leaveEdit(tester, 'B');

      UserSession().id = 8;
      await open(tester, loaded, enterEditing: false);
      expect(find.byType(NoteView), findsOneWidget);
      expect(restoredMessage, findsNothing);
      await closeApp(tester);

      UserSession().id = 7;
      await open(tester, loaded, enterEditing: false);
      expect(editorText(tester), 'B');
      expect(restoredMessage, findsOneWidget);
    });

    testWidgets('does not block the page when the storage fails',
        (tester) async {
      GetIt.instance.unregister<DraftService>();
      GetIt.instance
          .registerSingleton<DraftService>(_FailingEditDraftService());
      await open(tester, loaded);
      await tester.enterText(editor, 'B');
      await tester.tap(saveButton);
      await tester.pump();
      service.save.complete(_testNote(content: 'B', updatedAt: 200));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Note successfully updated.'), findsOneWidget);
      expect(find.byType(NoteView), findsOneWidget);
    });
  });

  group('note changed on another device', () {
    final editor = find.byKey(const ValueKey<String>('e2e-note-editor'));
    final saveButton = find.byKey(const ValueKey<String>('e2e-note-save'));
    final dialog = find.text('Note changed elsewhere');
    final changedText = find.textContaining('was changed on another device');
    final trashText = find.textContaining('was moved to the trash');
    final publicWarning = find.textContaining('makes it public');
    final saveAsNew = find.text('Save as new note');
    final overwrite = find.text('Overwrite');
    final cancel = find.text('Cancel');

    late _VersionedNotesService server;

    setUp(() {
      server = _VersionedNotesService(_testNote(content: 'A', updatedAt: 100));
      GetIt.instance.unregister<NotesService>();
      GetIt.instance.registerSingleton<NotesService>(server);
      UserSession().id = 7;
    });

    tearDown(() => UserSession().id = null);

    Future<EditDraft?> storedEdit() =>
        GetIt.instance<DraftService>().loadEditDraft(userId: 7, noteId: 42);

    String editorText(WidgetTester tester) =>
        tester.widget<TextField>(editor).controller!.text;

    List<int> sentVersions() =>
        [for (final update in server.updates) update.baseVersion];

    /// The save button shows an endless spinner while the dialog is open, so
    /// `pumpAndSettle` cannot be used.
    Future<void> pumpAnimations(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> tap(WidgetTester tester, Finder button) async {
      await tester.tap(button);
      await pumpAnimations(tester);
    }

    /// Pushes the page, already in the editor, over a host page.
    Future<void> open(
      WidgetTester tester, {
      bool fromDetailPage = true,
      Locale locale = const Locale('en'),
    }) async {
      final provider = NotesProvider(server);
      final linkedProvider = _NoopLinkedNotesProvider();
      addTearDown(provider.dispose);
      addTearDown(linkedProvider.dispose);
      await tester.pumpWidget(
        MultiProvider(
          key: UniqueKey(),
          providers: [
            ChangeNotifierProvider<NotesProvider>.value(value: provider),
            ChangeNotifierProvider<LinkedNotesProvider>.value(
              value: linkedProvider,
            ),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: Text('host page')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(
        Navigator.of(tester.element(find.text('host page'))).push(
          MaterialPageRoute<void>(
            builder: (_) => NoteDetail(
              noteId: 42,
              enterEditing: true,
              fromDetailPage: fromDetailPage,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(editor, findsOneWidget);
    }

    Future<void> tapSave(WidgetTester tester) async {
      // A message covers the button until it disappears.
      while (find.byType(SnackBar).evaluate().isNotEmpty) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tap(tester, saveButton);
    }

    Future<void> save(WidgetTester tester, String content) async {
      await tester.enterText(editor, content);
      await tapSave(tester);
    }

    /// Opens the note, changes it elsewhere and saves [content].
    Future<void> openConflict(
      WidgetTester tester, {
      String content = 'mine',
      bool fromDetailPage = true,
    }) async {
      await open(tester, fromDetailPage: fromDetailPage);
      server.change(content: 'theirs');
      await save(tester, content);
      expect(dialog, findsOneWidget);
    }

    /// The editor is usable, the edit is stored on [baseVersion], and Back asks.
    Future<void> expectEditKept(
      WidgetTester tester, {
      String content = 'mine',
      int baseVersion = 100,
    }) async {
      expect(dialog, findsNothing);
      expect(editorText(tester), content);
      expect((await storedEdit())?.content, content);
      expect((await storedEdit())?.baseVersion, baseVersion);
      // No spinner is left behind.
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tap(tester, cancel);
      expect(editorText(tester), content);
    }

    testWidgets('each save sends the version it is based on', (tester) async {
      server.stored = _testNote(content: 'A');
      await open(tester);
      await save(tester, 'B');
      await tap(tester, find.byIcon(Icons.edit));
      await save(tester, 'C');

      expect(sentVersions(), [0, 100]);
      expect(server.stored.content, 'C');
      expect(dialog, findsNothing);
    });

    testWidgets('a restored draft sends its stored version', (tester) async {
      await open(tester);
      await tester.enterText(editor, 'mine');
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      server.change(content: 'theirs');

      await open(tester);
      expect(editorText(tester), 'mine');
      await tapSave(tester);

      expect(sentVersions(), [100]);
      expect(dialog, findsOneWidget);
    });

    for (final fromDetailPage in [true, false]) {
      testWidgets(
          'save as new note, opened from '
          '${fromDetailPage ? 'the detail page' : 'a list'}', (tester) async {
        await open(tester, fromDetailPage: fromDetailPage);
        await tap(tester, find.text('M↓'));
        server.change(content: 'theirs', isPrivate: true);
        await save(tester, 'mine');
        await tap(tester, saveAsNew);

        expect(server.creates,
            [(content: 'mine', isPrivate: false, isMarkdown: true)]);
        expect(server.updates, hasLength(1));
        expect(server.stored.content, 'theirs');
        expect(find.text('Note saved successfully.'), findsOneWidget);
        expect(editor, findsNothing);
        expect(tester.widget<NoteView>(find.byType(NoteView)).note,
            same(server.stored));
        expect(find.text('Private'), findsOneWidget);
        expect(await storedEdit(), isNull);

        // The next edit starts from the version that is shown.
        await tap(tester, find.byIcon(Icons.edit));
        expect(editorText(tester), 'theirs');
        await save(tester, 'later');
        expect(sentVersions(), [100, 200]);
        expect(server.stored.content, 'later');
        expect(server.stored.isPrivate, isTrue);
      });
    }

    testWidgets('text typed while the new note is created is kept',
        (tester) async {
      await openConflict(tester);
      server.createGate = Completer<void>();
      await tap(tester, saveAsNew);
      await tester.enterText(editor, 'mine and more');
      server.createGate!.complete();
      await pumpAnimations(tester);

      expect(server.creates.single.content, 'mine');
      await expectEditKept(tester, content: 'mine and more');
      await tapSave(tester);
      expect(sentVersions(), [100, 100]);
      expect(dialog, findsOneWidget);
    });

    testWidgets('leaving while the new note is created removes the draft',
        (tester) async {
      await openConflict(tester);
      server.createGate = Completer<void>();
      await tap(tester, saveAsNew);
      await tester.pumpWidget(const SizedBox());
      server.createGate!.complete();
      await pumpAnimations(tester);

      expect(tester.takeException(), isNull);
      expect(await storedEdit(), isNull);
    });

    testWidgets('overwrite saves once more with the fetched version',
        (tester) async {
      await openConflict(tester);
      expect(changedText, findsOneWidget);
      expect(publicWarning, findsNothing);
      await tap(tester, overwrite);

      expect(sentVersions(), [100, 200]);
      expect(server.stored.content, 'mine');
      expect(server.creates, isEmpty);
      expect(find.text('Note successfully updated.'), findsOneWidget);
      expect(editor, findsNothing);
      expect(await storedEdit(), isNull);
      expect(coordinator.notifyCalls, 1);
    });

    testWidgets('overwrite asks again after another change', (tester) async {
      await openConflict(tester);
      server.beforeUpdates.add(() => server.change(content: 'theirs again'));
      await tap(tester, overwrite);
      expect(dialog, findsOneWidget);
      expect(server.stored.content, 'theirs again');

      await tap(tester, overwrite);
      expect(dialog, findsNothing);
      expect(sentVersions(), [100, 200, 300]);
      expect(server.stored.content, 'mine');
    });

    testWidgets('a note in the trash cannot be overwritten', (tester) async {
      await open(tester);
      server.change(isPrivate: true, toTrash: true);
      await save(tester, 'mine');

      expect(trashText, findsOneWidget);
      expect(changedText, findsNothing);
      expect(publicWarning, findsNothing);
      expect(overwrite, findsNothing);

      await tap(tester, saveAsNew);
      expect(server.creates.single.content, 'mine');
      expect(find.text('You are viewing a deleted note'), findsOneWidget);
    });

    testWidgets('warns when overwriting makes a private note public',
        (tester) async {
      await open(tester);
      server.change(isPrivate: true);
      await save(tester, 'mine');
      expect(publicWarning, findsOneWidget);

      await tap(tester, overwrite);
      expect(server.stored.isPrivate, isFalse);
    });

    for (final MapEntry(key: name, value: dismiss)
        in <String, Future<void> Function(WidgetTester)>{
      'Cancel': (tester) => tester.tap(cancel),
      'a tap outside': (tester) => tester.tapAt(const Offset(5, 5)),
      'Back': (tester) => tester.binding.handlePopRoute(),
    }.entries) {
      testWidgets('$name keeps the edit and the next save asks again',
          (tester) async {
        await openConflict(tester);
        await dismiss(tester);
        await pumpAnimations(tester);
        await expectEditKept(tester);

        await tapSave(tester);
        expect(dialog, findsOneWidget);
        expect(sentVersions(), [100, 100]);
        expect(server.stored.content, 'theirs');
      });
    }

    testWidgets('a failed create keeps the edit', (tester) async {
      await openConflict(tester);
      server.failCreate = true;
      await tap(tester, saveAsNew);
      expect(find.textContaining('create failed'), findsOneWidget);
      await expectEditKept(tester);
    });

    testWidgets('a failed overwrite keeps the edit', (tester) async {
      await openConflict(tester);
      server.failUpdate = true;
      await tap(tester, overwrite);
      expect(find.textContaining('update failed'), findsOneWidget);
      await expectEditKept(tester);

      await tapSave(tester);
      expect(dialog, findsOneWidget);
      expect(sentVersions(), [100, 200, 100]);
    });

    testWidgets('a failed fetch after the conflict keeps the edit',
        (tester) async {
      await open(tester);
      server
        ..change(content: 'theirs')
        ..failGet = true;
      await save(tester, 'mine');
      expect(find.textContaining('get failed'), findsOneWidget);
      await expectEditKept(tester);
    });

    testWidgets('a failed save that was stored is no conflict for a later edit',
        (tester) async {
      await open(tester);
      server.loseUpdateResponse = true;
      await save(tester, 'B');
      await save(tester, 'C');

      expect(dialog, findsNothing);
      expect(sentVersions(), [100, 100, 200]);
      expect(server.stored.content, 'C');
      expect(editor, findsNothing);
      expect(await storedEdit(), isNull);
    });

    testWidgets('a failed save that was stored, then a change elsewhere, asks',
        (tester) async {
      await open(tester);
      server.loseUpdateResponse = true;
      await save(tester, 'B');
      server.change(content: 'theirs');
      await save(tester, 'C');

      expect(dialog, findsOneWidget);
      expect(server.stored.content, 'theirs');
    });

    testWidgets('a failed overwrite that was stored is no conflict',
        (tester) async {
      await openConflict(tester);
      server.loseUpdateResponse = true;
      await tap(tester, overwrite);
      expect(server.stored.content, 'mine');
      await save(tester, 'mine 2');

      expect(dialog, findsNothing);
      expect(sentVersions(), [100, 200, 100, 300]);
      expect(server.stored.content, 'mine 2');
    });

    testWidgets('asks when the note changes again during the automatic retry',
        (tester) async {
      await open(tester);
      server.loseUpdateResponse = true;
      await save(tester, 'B');

      // The first request of this save is the conflict, the second the retry.
      server.beforeUpdates
          .addAll([() {}, () => server.change(content: 'theirs')]);
      await save(tester, 'C');

      expect(dialog, findsOneWidget);
      expect(sentVersions(), [100, 100, 200]);
      await tap(tester, overwrite);
      expect(sentVersions(), [100, 100, 200, 300]);
      expect(server.stored.content, 'C');
    });

    testWidgets('no dialog appears after the user has left', (tester) async {
      await open(tester);
      server
        ..change(content: 'theirs')
        ..updateGate = Completer<void>();
      await save(tester, 'mine');
      await tester.binding.handlePopRoute();
      await pumpAnimations(tester);
      await tester.tap(find.text('Yes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(NoteDetail), findsOneWidget);

      // The page is still in its exit animation.
      server.updateGate!.complete();
      await pumpAnimations(tester);
      expect(find.byType(NoteDetail), findsNothing);
      expect(dialog, findsNothing);
      expect(server.updates, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    for (final (locale, title) in [
      (const Locale('en'), 'Note changed elsewhere'),
      (const Locale('zh'), '笔记已在别处更改'),
    ]) {
      testWidgets('the dialog fits a small phone in $locale', (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await open(tester, locale: locale);
        server.change(isPrivate: true);
        await save(tester, 'mine');

        expect(find.text(title), findsOneWidget);
        expect(find.byType(TextButton), findsNWidgets(3));
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('published time re-renders when timezone data becomes ready',
      (tester) async {
    TimezoneHelper.resetForTesting();
    UserSession().userSettings = [
      UserSettings(
        id: 1,
        userId: 1,
        settingName: AppConstants.timezone,
        settingValue: 'Pacific/Kiritimati',
      ),
    ];
    addTearDown(() {
      UserSession().userSettings = null;
      TimezoneHelper.resetForTesting();
    });

    final deferredData = Completer<ByteData>();
    final initialization = TimezoneHelper.initialize(
      assetBundle: _DeferredAssetBundle(deferredData.future),
    );
    final note = Note(
      id: 42,
      userId: 7,
      content: 'timezone detail',
      isPrivate: false,
      isLong: false,
      isMarkdown: false,
      createdAt: DateTime.utc(1999, 11, 28, 18).millisecondsSinceEpoch ~/ 1000,
    );
    final provider = _BehaviorNotesProvider(note);
    addTearDown(provider.dispose);

    await pumpBehaviorNoteDetail(tester, provider, note);
    final fallback = TimezoneHelper.formatDateTime(
      DateTime.fromMillisecondsSinceEpoch(note.createdAt * 1000),
      'Pacific/Kiritimati',
      'yyyy-MM-dd HH:mm',
    );
    expect(find.textContaining(fallback.substring(0, 10)), findsOneWidget);
    expect(find.textContaining(fallback.substring(11)), findsOneWidget);

    deferredData.complete(await rootBundle.load(TimezoneHelper.assetPath));
    await initialization;
    await tester.pump();
    expect(find.textContaining('1999-11-29'), findsOneWidget);
    expect(find.textContaining('08:00'), findsOneWidget);
  });
}
