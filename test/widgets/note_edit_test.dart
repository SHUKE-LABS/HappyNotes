import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/file_uploader_api.dart';
import 'package:happy_notes/apis/note_tag_api.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/screens/components/controllers/html_to_markdown_converter.dart';
import 'package:happy_notes/screens/components/ios_paste_button.dart';
import 'package:happy_notes/screens/components/markdown_toolbar.dart';
import 'package:happy_notes/screens/components/note_edit.dart';
import 'package:happy_notes/services/clipboard_service.dart';
import 'package:happy_notes/services/image_service.dart';
import 'package:happy_notes/services/note_tag_service.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:provider/provider.dart';
import '../test_helpers/seq_logger_setup.dart';

class _RecordingClipboardService extends ClipboardService {
  int readCount = 0;

  @override
  Future<ClipboardContent> readClipboardContent() async {
    readCount++;
    return const ClipboardContent(text: 'pasted text');
  }
}

class _FakeImageService extends ImageService {
  _FakeImageService() : super(fileUploaderApi: FileUploaderApi());
}

class _FakeNoteTagApi extends NoteTagApi {
  final List<Map<String, dynamic>> tags;

  _FakeNoteTagApi([this.tags = const []]);

  @override
  Future<Response<dynamic>> getMyTagCloud() async => Response<dynamic>(
        requestOptions: RequestOptions(),
        data: {'successful': true, 'data': tags},
      );
}

String _platformName(TargetPlatform platform) {
  switch (platform) {
    case TargetPlatform.android:
      return 'android';
    case TargetPlatform.macOS:
      return 'macos';
    default:
      return 'linux';
  }
}

Future<void> _sendChord(
  WidgetTester tester,
  TargetPlatform platform,
  List<LogicalKeyboardKey> modifiers,
  LogicalKeyboardKey key,
) async {
  final platformName = _platformName(platform);
  for (final modifier in modifiers) {
    await tester.sendKeyDownEvent(modifier, platform: platformName);
  }
  await tester.sendKeyEvent(key, platform: platformName);
  for (final modifier in modifiers.reversed) {
    await tester.sendKeyUpEvent(modifier, platform: platformName);
  }
  await tester.pump();
}

void main() {
  late _RecordingClipboardService clipboardService;

  setUpAll(setupSeqLoggerForTesting);

  setUp(() async {
    await di.locator.reset();
    clipboardService = _RecordingClipboardService();
    di.locator.registerSingleton<ClipboardService>(clipboardService);
    di.locator.registerSingleton<HtmlToMarkdownConverter>(
      HtmlToMarkdownConverter(),
    );
    di.locator.registerSingleton<ImageService>(_FakeImageService());
    di.locator.registerSingleton<NoteTagService>(
      NoteTagService(noteTagApi: _FakeNoteTagApi()),
    );
  });

  tearDown(() async {
    await di.locator.reset();
  });

  testWidgets('uses Cmd+V only for rich paste on macOS',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final noteModel = NoteModel(isMarkdown: true);
    var submitCount = 0;

    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<NoteModel>.value(
              value: noteModel,
              child: NoteEdit(onSubmit: () => submitCount++),
            ),
          ),
        ),
      );
      await tester.pump();
      noteModel.requestFocus();
      await tester.pump();
      expect(noteModel.focusNode.hasFocus, isTrue);

      await _sendChord(
        tester,
        TargetPlatform.macOS,
        [LogicalKeyboardKey.metaLeft],
        LogicalKeyboardKey.keyV,
      );
      expect(clipboardService.readCount, 1);

      clipboardService.readCount = 0;
      await _sendChord(
        tester,
        TargetPlatform.macOS,
        [LogicalKeyboardKey.controlLeft],
        LogicalKeyboardKey.keyV,
      );
      expect(clipboardService.readCount, 0);

      await _sendChord(
        tester,
        TargetPlatform.macOS,
        [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.metaLeft],
        LogicalKeyboardKey.keyV,
      );
      expect(clipboardService.readCount, 0);

      await _sendChord(
        tester,
        TargetPlatform.macOS,
        [LogicalKeyboardKey.controlLeft],
        LogicalKeyboardKey.enter,
      );
      expect(submitCount, 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      await tester.pumpWidget(const SizedBox());
      noteModel.dispose();
    }
  });

  testWidgets('uses Ctrl+V only for rich paste on Android',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final noteModel = NoteModel(isMarkdown: true);
    var submitCount = 0;

    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<NoteModel>.value(
              value: noteModel,
              child: NoteEdit(onSubmit: () => submitCount++),
            ),
          ),
        ),
      );
      await tester.pump();
      noteModel.requestFocus();
      await tester.pump();
      expect(noteModel.focusNode.hasFocus, isTrue);

      await _sendChord(
        tester,
        TargetPlatform.android,
        [LogicalKeyboardKey.controlLeft],
        LogicalKeyboardKey.keyV,
      );
      expect(clipboardService.readCount, 1);

      clipboardService.readCount = 0;
      await _sendChord(
        tester,
        TargetPlatform.android,
        [LogicalKeyboardKey.metaLeft],
        LogicalKeyboardKey.keyV,
      );
      expect(clipboardService.readCount, 0);

      await _sendChord(
        tester,
        TargetPlatform.android,
        [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.metaLeft],
        LogicalKeyboardKey.keyV,
      );
      expect(clipboardService.readCount, 0);

      await _sendChord(
        tester,
        TargetPlatform.android,
        [LogicalKeyboardKey.controlLeft],
        LogicalKeyboardKey.enter,
      );
      expect(submitCount, 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      await tester.pumpWidget(const SizedBox());
      noteModel.dispose();
    }
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('a tag picked from the list goes into the text on $platform',
        (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      di.locator.unregister<NoteTagService>();
      di.locator.registerSingleton<NoteTagService>(
        NoteTagService(
          noteTagApi: _FakeNoteTagApi([
            {'tag': 'travel', 'count': 3},
            {'tag': 'food', 'count': 1},
          ]),
        ),
      );
      final noteModel = NoteModel();
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: HappyTheme.light(),
            home: Scaffold(
              body: ChangeNotifierProvider<NoteModel>.value(
                value: noteModel,
                child: const NoteEdit(),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'hello #');
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pumpAndSettle();

        await tester.tap(find.text('food'));
        await tester.pumpAndSettle();

        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.controller!.text, 'hello #food ');
        expect(field.controller!.selection.baseOffset, 12);
        expect(noteModel.content, 'hello #food ');
        expect(find.text('travel'), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
        await tester.pumpWidget(const SizedBox());
        noteModel.dispose();
      }
    });
  }

  testWidgets('every tag in a long list can be picked on a small screen',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.reset);
    final tags = [
      for (var i = 0; i < 25; i++) {'tag': 'some-tag-$i', 'count': 25 - i},
    ];
    di.locator.unregister<NoteTagService>();
    di.locator.registerSingleton<NoteTagService>(
      NoteTagService(noteTagApi: _FakeNoteTagApi(tags)),
    );

    for (final tag in ['some-tag-0', 'some-tag-12', 'some-tag-24']) {
      final noteModel = NoteModel();
      await tester.pumpWidget(
        MaterialApp(
          theme: HappyTheme.light(),
          home: Scaffold(
            body: ChangeNotifierProvider<NoteModel>.value(
              value: noteModel,
              child: const NoteEdit(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), '#');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text(tag));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text(tag)).bottom, lessThan(640 - 280));
      await tester.tap(find.text(tag));
      await tester.pumpAndSettle();
      expect(noteModel.content, '#$tag ');

      await tester.pumpWidget(const SizedBox());
      noteModel.dispose();
    }
  });

  group('paste button choice', () {
    const channel = MethodChannel(ClipboardService.pasteControlId);
    late List<int> createdViews;

    /// Pumps the editor as it starts on [platform], where the native side
    /// answers [supported].
    Future<NoteModel> pumpEditor(
      WidgetTester tester,
      TargetPlatform platform, {
      required bool supported,
    }) async {
      debugDefaultTargetPlatformOverride = platform;
      createdViews = [];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => supported);
      messenger.setMockMethodCallHandler(SystemChannels.platform_views,
          (call) async {
        if (call.method == 'create') {
          createdViews.add((call.arguments as Map)['id'] as int);
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      });

      await clipboardService.initialize();
      final noteModel = NoteModel(isMarkdown: true);
      await tester.pumpWidget(
        MaterialApp(
          theme: HappyTheme.light(),
          home: Scaffold(
            body: ChangeNotifierProvider<NoteModel>.value(
              value: noteModel,
              child: const NoteEdit(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return noteModel;
    }

    for (final (platform, supported, usesSystemButton) in [
      (TargetPlatform.iOS, true, true),
      (TargetPlatform.iOS, false, false),
      (TargetPlatform.android, true, false),
      (TargetPlatform.macOS, true, false),
    ]) {
      testWidgets('$platform, supported: $supported', (tester) async {
        try {
          final noteModel =
              await pumpEditor(tester, platform, supported: supported);

          expect(find.byType(IosPasteButton),
              usesSystemButton ? findsOneWidget : findsNothing);
          expect(find.byIcon(Icons.paste),
              usesSystemButton ? findsNothing : findsOneWidget);

          await tester.pumpWidget(const SizedBox());
          noteModel.dispose();
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }

    testWidgets('a blank system button gives way to the app button',
        (tester) async {
      try {
        final noteModel =
            await pumpEditor(tester, TargetPlatform.iOS, supported: true);
        // iOS asks for up to 41.3 x 34.3 points, on every screen width.
        final size = tester.getSize(find.byType(IosPasteButton));
        expect(size.width, greaterThanOrEqualTo(41.34));
        expect(size.height, greaterThanOrEqualTo(34.34));

        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          '${ClipboardService.pasteControlId}_${createdViews.single}',
          const StandardMethodCodec()
              .encodeMethodCall(const MethodCall('notDrawn', 'size 1 x 1')),
          null,
        );
        await tester.pump();

        expect(find.byType(IosPasteButton), findsNothing);
        expect(find.byIcon(Icons.paste), findsOneWidget);
        await tester.tap(find.byIcon(Icons.paste));
        await tester.pump();
        expect(clipboardService.readCount, 1);

        await tester.pumpWidget(const SizedBox());
        noteModel.dispose();

        // The next editor tries the system button again.
        final nextNoteModel =
            await pumpEditor(tester, TargetPlatform.iOS, supported: true);
        expect(find.byType(IosPasteButton), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        nextNoteModel.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('system button pastes, keeps focus and yields to the spinner',
        (tester) async {
      try {
        final noteModel =
            await pumpEditor(tester, TargetPlatform.iOS, supported: true);
        expect(noteModel.focusNode.hasFocus, isTrue);

        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          '${ClipboardService.pasteControlId}_${createdViews.single}',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('paste', {'text': 'from iOS'}),
          ),
          null,
        );
        await tester.pump();

        expect(noteModel.content, 'from iOS');
        expect(clipboardService.readCount, 0);
        expect(noteModel.focusNode.hasFocus, isTrue);

        noteModel.setPasting(true);
        await tester.pump();
        expect(find.byType(IosPasteButton), findsNothing);
        expect(
          find.descendant(
            of: find.byTooltip('Paste'),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );

        await tester.pumpWidget(const SizedBox());
        noteModel.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  testWidgets('switches toolbar geometry and placement by width and platform',
      (tester) async {
    final noteModel = NoteModel(isMarkdown: true);
    try {
      Future<void> pumpEditor(Size size) {
        return tester.pumpWidget(
          MaterialApp(
            theme: HappyTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(size: size),
              child: Scaffold(
                body: ChangeNotifierProvider<NoteModel>.value(
                  value: noteModel,
                  child: NoteEdit(onSubmit: () {}),
                ),
              ),
            ),
          ),
        );
      }

      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await pumpEditor(const Size(390, 600));
      await tester.pump();

      expect(tester.getSize(find.byType(MarkdownToolbar)).height, 36);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.format_bold)).size,
        18,
      );
      expect(
        tester.getRect(find.byType(MarkdownToolbar)).top,
        lessThan(tester
            .getRect(find.byKey(
              const ValueKey<String>('e2e-note-editor'),
            ))
            .top),
      );

      await pumpEditor(const Size(800, 600));
      expect(tester.getSize(find.byType(MarkdownToolbar)).height, 40);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.format_bold)).size,
        20,
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await pumpEditor(const Size(800, 600));
      expect(
        tester.getRect(find.byType(MarkdownToolbar)).top,
        greaterThan(tester
            .getRect(find.byKey(
              const ValueKey<String>('e2e-note-editor'),
            ))
            .bottom),
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
      noteModel.dispose();
    }
  });

  testWidgets('keeps the hint and controls privacy-aware', (tester) async {
    final noteModel = NoteModel(isPrivate: true, isMarkdown: true);
    addTearDown(noteModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: Scaffold(
          body: ChangeNotifierProvider<NoteModel>.value(
            value: noteModel,
            child: NoteEdit(onSubmit: () {}, isSaving: true),
          ),
        ),
      ),
    );
    await tester.pump();

    final privateHint = tester
        .widget<TextField>(find.byKey(
          const ValueKey<String>('e2e-note-editor'),
        ))
        .decoration
        ?.hintText;
    expect(privateHint, isNotEmpty);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<InkWell>(find.byKey(
            const ValueKey<String>('e2e-note-save'),
          ))
          .onTap,
      isNull,
    );
    expect(
      tester
          .widget<InkWell>(find.byKey(
            const ValueKey<String>('e2e-note-privacy'),
          ))
          .onTap,
      isNull,
    );
  });

  testWidgets('uses one privacy-colored outer frame when focused',
      (tester) async {
    final noteModel = NoteModel(isPrivate: false, isMarkdown: true);
    addTearDown(noteModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: Scaffold(
          body: ChangeNotifierProvider<NoteModel>.value(
            value: noteModel,
            child: NoteEdit(onSubmit: () {}),
          ),
        ),
      ),
    );
    await tester.pump();

    noteModel.requestFocus();
    await tester.pump(const Duration(milliseconds: 200));

    final inputDecoration =
        tester.widget<InputDecorator>(find.byType(InputDecorator)).decoration;
    expect(inputDecoration.enabledBorder, same(InputBorder.none));
    expect(inputDecoration.focusedBorder, same(InputBorder.none));
    expect(inputDecoration.errorBorder, same(InputBorder.none));
    expect(inputDecoration.focusedErrorBorder, same(InputBorder.none));
    expect(inputDecoration.disabledBorder, same(InputBorder.none));

    Border outerBorder() {
      final decoration = tester
          .widget<AnimatedContainer>(find.byType(AnimatedContainer))
          .decoration! as BoxDecoration;
      return decoration.border! as Border;
    }

    var border = outerBorder();
    expect(border.top.color, HappyColors.light.accent);
    expect(border.top.width, 2);
    expect(border.left.width, 2);
    expect(border.right.width, 2);
    expect(border.bottom.width, 2);

    noteModel.togglePrivate();
    await tester.pump(const Duration(milliseconds: 200));
    border = outerBorder();
    expect(border.top.color, HappyColors.light.privateAccent);
    expect(border.top.width, 2);
    expect(border.left.width, 2);
    expect(border.right.width, 2);
    expect(border.bottom.width, 2);
  });

  testWidgets('privacy toggle updates the note model and icon', (tester) async {
    final noteModel = NoteModel(isPrivate: true, isMarkdown: true);
    addTearDown(noteModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: Scaffold(
          body: ChangeNotifierProvider<NoteModel>.value(
            value: noteModel,
            child: NoteEdit(onSubmit: () {}),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(noteModel.isPrivate, isTrue);
    expect(find.byIcon(Icons.lock), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-privacy')));
    await tester.pump();

    expect(noteModel.isPrivate, isFalse);
    expect(find.byIcon(Icons.lock_open), findsOneWidget);
  });

  testWidgets('caches the hint across focus changes and follows privacy',
      (tester) async {
    final noteModel = NoteModel(isPrivate: true, isMarkdown: true);
    addTearDown(noteModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: Scaffold(
          body: ChangeNotifierProvider<NoteModel>.value(
            value: noteModel,
            child: NoteEdit(onSubmit: () {}),
          ),
        ),
      ),
    );
    await tester.pump();

    final editor = find.byKey(const ValueKey<String>('e2e-note-editor'));
    String hint() => tester.widget<TextField>(editor).decoration!.hintText!;
    final l10n = tester.element(editor).l10n;
    final privatePrompts = <String>{
      l10n.privatePromptSmile,
      l10n.privatePromptGrateful,
      l10n.privatePromptJoy,
      l10n.privatePromptGoal,
      l10n.privatePromptLearned,
      l10n.privatePromptChallenge,
      l10n.privatePromptWitnessedKindness,
      l10n.privatePromptPerformedKindness,
      l10n.privatePromptFavoriteQuote,
      l10n.privatePromptFavoriteSaying,
      l10n.privatePromptPlace,
      l10n.privatePromptVictory,
      l10n.privatePromptLookingForward,
      l10n.privatePromptAdviceHelpful,
    };
    final publicPrompts = <String>{
      l10n.publicPromptTip,
      l10n.publicPromptHack,
      l10n.publicPromptBook,
      l10n.publicPromptMovie,
      l10n.publicPromptExperience,
      l10n.publicPromptAdvice,
      l10n.publicPromptHobby,
      l10n.publicPromptActivity,
      l10n.publicPromptFact,
      l10n.publicPromptTrivia,
      l10n.publicPromptRecipe,
      l10n.publicPromptDish,
      l10n.publicPromptWonderfulPlace,
      l10n.publicPromptMotivatingQuote,
      l10n.publicPromptMotivatingQuoteShort,
      l10n.publicPromptMotivatingSaying,
      l10n.publicPromptProduct,
      l10n.publicPromptService,
    };

    final privateHint = hint();
    expect(privatePrompts, contains(privateHint));

    noteModel.unfocus();
    await tester.pump();
    noteModel.requestFocus();
    await tester.pump();
    expect(hint(), privateHint);

    noteModel.togglePrivate();
    await tester.pump();
    expect(publicPrompts, contains(hint()));
  });

  testWidgets('pointer down closes the tag suggestion overlay', (tester) async {
    await di.locator.unregister<NoteTagService>();
    di.locator.registerSingleton<NoteTagService>(
      NoteTagService(
        noteTagApi: _FakeNoteTagApi([
          {'tag': 'work', 'count': 1},
        ]),
      ),
    );
    final noteModel = NoteModel(isMarkdown: true);
    addTearDown(noteModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: Scaffold(
          body: ChangeNotifierProvider<NoteModel>.value(
            value: noteModel,
            child: NoteEdit(onSubmit: () {}),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Tag'));
    await tester.pump();
    await tester.pump();
    expect(find.text('work'), findsOneWidget);

    final editorRect = tester.getRect(
      find.byKey(const ValueKey<String>('e2e-note-editor')),
    );
    await tester.tapAt(editorRect.topLeft + const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('work'), findsNothing);
  });
}
