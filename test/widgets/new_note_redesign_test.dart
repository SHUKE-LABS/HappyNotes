import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/create_note_fab.dart';
import 'package:happy_notes/screens/components/hour_picker_dialog.dart';
import 'package:happy_notes/screens/components/image_warning_dialog.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/services/draft_service.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingNotesProvider extends NotesProvider {
  _RecordingNotesProvider(this.savedNote) : super(NotesService());

  final Note savedNote;
  int saveCalls = 0;
  String? savedContent;
  String? savedPublishDateTime;

  @override
  Future<Note?> addNote(
    String content, {
    bool isPrivate = false,
    bool isMarkdown = false,
    String publishDateTime = '',
  }) async {
    saveCalls++;
    savedContent = content;
    savedPublishDateTime = publishDateTime;
    return savedNote;
  }
}

Note _savedNote() => Note(
      id: 1,
      userId: 1,
      content: 'saved note',
      isPrivate: true,
      isLong: false,
      isMarkdown: false,
      createdAt: 1700000000,
      tags: const [],
    );

void main() {
  setUp(() async {
    await di.locator.reset();
    di.init();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    UserSession().id = 1;
  });

  tearDown(() async {
    UserSession().id = null;
    await di.locator.reset();
  });

  Future<void> pumpNewNote(
    WidgetTester tester,
    NewNote newNote, {
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: HappyTheme.light(),
        home: newNote,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpRoutedNewNote(
    WidgetTester tester,
    _RecordingNotesProvider notesProvider, {
    DateTime? date,
    String? initialTag,
  }) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: MaterialApp(
          theme: HappyTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const ValueKey<String>('open-new-note'),
                onPressed: () => Navigator.of(context).push<Note>(
                  MaterialPageRoute<Note>(
                    builder: (_) => NewNote(
                      isPrivate: true,
                      date: date,
                      initialTag: initialTag,
                    ),
                  ),
                ),
                child: const Text('Open note'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey<String>('open-new-note')));
    await tester.pumpAndSettle();
  }

  testWidgets('keeps dated title and editor save/privacy keys', (tester) async {
    await pumpNewNote(
      tester,
      NewNote(
        isPrivate: true,
        date: DateTime(2026, 12, 5),
      ),
    );

    expect(find.text('Private note on 05-Dec-2026'), findsOneWidget);
    expect(
        find.byKey(const ValueKey<String>('e2e-note-editor')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('e2e-note-save')), findsOneWidget);
    expect(find.byIcon(Icons.lock), findsOneWidget);
  });

  testWidgets('uses readable ink for the editor AppBar title', (tester) async {
    await pumpNewNote(tester, const NewNote(isPrivate: false));

    final title = tester.widget<Text>(find.text('Public note'));
    expect(title.style?.color, HappyColors.light.ink);
  });

  testWidgets('uses the Chinese calendar order in dated title', (tester) async {
    await pumpNewNote(
      tester,
      NewNote(
        isPrivate: true,
        date: DateTime(2026, 12, 6),
      ),
      locale: const Locale('zh'),
    );

    expect(find.textContaining('2026年12月6日'), findsOneWidget);
    expect(find.textContaining('06-12月-2026'), findsNothing);
  });

  testWidgets('restores a draft but skips it when an initial tag is supplied',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      // Stored by a version without per-user drafts.
      'happy_notes_draft': jsonEncode(<String, Object>{
        'content': 'restored draft',
        'isPrivate': false,
        'isMarkdown': true,
        'savedAt': DateTime.now().toIso8601String(),
      }),
    });

    await pumpNewNote(tester, const NewNote(isPrivate: true));
    expect(
      tester
          .widget<TextField>(find.byKey(
            const ValueKey<String>('e2e-note-editor'),
          ))
          .controller
          ?.text,
      'restored draft',
    );
    expect(find.textContaining('Draft restored from'), findsOneWidget);

    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .removeCurrentSnackBar();
    await tester.pump();
    await pumpNewNote(
      tester,
      const NewNote(
        key: ValueKey<String>('initial-tag-note'),
        isPrivate: true,
        initialTag: 'work',
      ),
    );
    expect(find.textContaining('Draft restored from'), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(
            const ValueKey<String>('e2e-note-editor'),
          ))
          .controller
          ?.text,
      '#work ',
    );
  });

  testWidgets('autosaves edits and resets when the draft is cleared elsewhere',
      (tester) async {
    await pumpNewNote(tester, const NewNote(isPrivate: true));
    final editor = find.byKey(const ValueKey<String>('e2e-note-editor'));

    await tester.enterText(editor, 'draft text');
    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-privacy')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    final prefs = await SharedPreferences.getInstance();
    final savedDraft = jsonDecode(
      prefs.getString('happy_notes_draft_1')!,
    ) as Map<String, dynamic>;
    expect(savedDraft['content'], 'draft text');
    expect(savedDraft['isPrivate'], isFalse);

    await di.locator<DraftService>().clearDraft();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    expect(tester.widget<TextField>(editor).controller!.text, isEmpty);
    expect(find.byIcon(Icons.lock), findsOneWidget);
    expect(prefs.getString('happy_notes_draft_1'), isNull);
  });

  testWidgets('hour picker supports all hours and cancel aborts a dated save',
      (tester) async {
    int? selectedHour;
    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selectedHour = await HourPickerDialog.show(
                  context,
                  DateTime(2026, 12, 5),
                );
              },
              child: const Text('Open hour picker'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open hour picker'));
    await tester.pump();
    expect(find.byType(ElevatedButton), findsNWidgets(24));
    expect(find.text('07'), findsOneWidget);

    final currentHour = DateTime.now().hour.toString().padLeft(2, '0');
    final currentHourButton = find.ancestor(
      of: find.text(currentHour),
      matching: find.byType(ElevatedButton),
    );
    expect(currentHourButton, findsOneWidget);
    expect(
      tester
          .widget<ElevatedButton>(currentHourButton)
          .style
          ?.backgroundColor
          ?.resolve(<WidgetState>{}),
      HappyColors.light.accentSoft,
    );

    await tester.tap(find.text('09'));
    await tester.pumpAndSettle();
    expect(selectedHour, 9);

    selectedHour = 123;
    await tester.tap(find.text('Open hour picker'));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(selectedHour, isNull);
  });

  testWidgets('dated save uses selected hour and current minute/second',
      (tester) async {
    final notesProvider = _RecordingNotesProvider(_savedNote());
    addTearDown(notesProvider.dispose);
    final date = DateTime(2026, 12, 5);
    await pumpRoutedNewNote(tester, notesProvider, date: date);

    await tester.enterText(
      find.byKey(const ValueKey<String>('e2e-note-editor')),
      'dated note',
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-save')));
    await tester.pump();
    expect(find.textContaining('Choose an hour'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(notesProvider.saveCalls, 0);

    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-save')));
    await tester.pump();
    final beforeSelection = DateTime.now();
    await tester.tap(find.text('09'));
    await tester.pumpAndSettle();

    expect(notesProvider.saveCalls, 1);
    final saved = DateFormat('yyyy-MM-dd HH:mm:ss').parse(
      notesProvider.savedPublishDateTime!,
    );
    expect(saved.year, date.year);
    expect(saved.month, date.month);
    expect(saved.day, date.day);
    expect(saved.hour, 9);
    expect(saved.minute, beforeSelection.minute);
    expect((saved.second - beforeSelection.second).abs(), lessThanOrEqualTo(2));
  });

  testWidgets('back guard shows the unsaved changes dialog and clears on yes',
      (tester) async {
    final notesProvider = _RecordingNotesProvider(_savedNote());
    addTearDown(notesProvider.dispose);
    await pumpRoutedNewNote(tester, notesProvider);

    final editor = find.byKey(const ValueKey<String>('e2e-note-editor'));
    await tester.enterText(editor, 'unsaved note');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    expect(find.text('Unsaved changes'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsNothing);
    expect(editor, findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(editor, findsNothing);
    expect(
      (await SharedPreferences.getInstance()).getString('happy_notes_draft_1'),
      isNull,
    );
  });

  group('composer opened from a tag', () {
    final editor = find.byKey(const ValueKey<String>('e2e-note-editor'));
    final storedDraft = jsonEncode(<String, Object>{
      'content': 'half an hour of writing',
      'isPrivate': false,
      'isMarkdown': true,
      'savedAt': DateTime(2026, 12, 1).toIso8601String(),
    });

    Future<String?> readStoredDraft() async =>
        (await SharedPreferences.getInstance())
            .getString('happy_notes_draft_1');

    Future<_RecordingNotesProvider> openTagged(
      WidgetTester tester, {
      String? draft,
    }) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        if (draft != null) 'happy_notes_draft_1': draft,
      });
      final notesProvider = _RecordingNotesProvider(_savedNote());
      addTearDown(notesProvider.dispose);
      await pumpRoutedNewNote(tester, notesProvider, initialTag: 'work');
      expect(tester.widget<TextField>(editor).controller!.text, '#work ');
      return notesProvider;
    }

    Future<void> type(WidgetTester tester) async {
      await tester.enterText(editor, '#work typed text');
      await tester.pumpAndSettle();
    }

    Future<void> discard(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yes'));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
    }

    Future<void> save(
      WidgetTester tester,
      _RecordingNotesProvider notesProvider,
    ) async {
      await tester.tap(find.byKey(const ValueKey<String>('e2e-note-save')));
      await tester.pumpAndSettle();
      expect(notesProvider.savedContent, '#work typed text');
      expect(editor, findsNothing);
    }

    testWidgets('keeps a stored draft when opened and closed', (tester) async {
      await openTagged(tester, draft: storedDraft);
      expect(await readStoredDraft(), storedDraft);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
      expect(await readStoredDraft(), storedDraft);
    });

    testWidgets('keeps a stored draft when typed text is discarded',
        (tester) async {
      await openTagged(tester, draft: storedDraft);
      await type(tester);
      expect(await readStoredDraft(), storedDraft);

      await discard(tester);
      expect(await readStoredDraft(), storedDraft);
    });

    testWidgets('keeps a stored draft when its note is saved', (tester) async {
      final notesProvider = await openTagged(tester, draft: storedDraft);
      await type(tester);

      await save(tester, notesProvider);
      expect(await readStoredDraft(), storedDraft);
    });

    testWidgets('keeps its text when the stored draft is cleared elsewhere',
        (tester) async {
      await openTagged(tester, draft: storedDraft);
      await type(tester);

      await di.locator<DraftService>().clearDraft();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(editor).controller!.text,
        '#work typed text',
      );
      expect(await readStoredDraft(), isNull);
    });

    testWidgets('without a stored draft, stores typed text until discarded',
        (tester) async {
      await openTagged(tester);
      await type(tester);
      final stored =
          jsonDecode((await readStoredDraft())!) as Map<String, dynamic>;
      expect(stored['content'], '#work typed text');

      await discard(tester);
      expect(await readStoredDraft(), isNull);
    });

    testWidgets('without a stored draft, stores typed text until saved',
        (tester) async {
      final notesProvider = await openTagged(tester);
      await type(tester);
      final stored =
          jsonDecode((await readStoredDraft())!) as Map<String, dynamic>;
      expect(stored['content'], '#work typed text');

      await save(tester, notesProvider);
      expect(await readStoredDraft(), isNull);
    });

    testWidgets('treats a corrupt stored draft as no draft', (tester) async {
      await openTagged(tester, draft: 'not json');
      await type(tester);
      final stored =
          jsonDecode((await readStoredDraft())!) as Map<String, dynamic>;
      expect(stored['content'], '#work typed text');
    });
  });

  testWidgets('image warning is modal, checked by default, and persists choice',
      (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<bool>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const ImageWarningDialog(),
                );
              },
              child: const Text('Open warning'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open warning'));
    await tester.pump();
    expect(find.text('Privacy Warning'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);

    await tester.tapAt(const Offset(1, 1));
    await tester.pump();
    expect(find.text('Privacy Warning'), findsOneWidget);

    await tester.tap(find.text('I understand'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(
      (await SharedPreferences.getInstance()).getBool('hideImageWarning'),
      isTrue,
    );
  });

  testWidgets('CreateNoteFAB shows the localized success message after save',
      (tester) async {
    final notesProvider = _RecordingNotesProvider(_savedNote());
    addTearDown(notesProvider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: MaterialApp(
          theme: HappyTheme.light(),
          home: const Scaffold(
            body: SizedBox.shrink(),
            floatingActionButton: CreateNoteFAB(
              isPrivate: true,
              heroTag: 'new-note-test-fab',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('e2e-note-editor')),
      'fab note',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-save')));
    await tester.pumpAndSettle();

    expect(notesProvider.saveCalls, 1);
    expect(find.text('Note saved successfully.'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getString('happy_notes_draft_1'),
      isNull,
    );
  });
}
