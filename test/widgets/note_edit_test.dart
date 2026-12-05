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
import 'package:happy_notes/screens/components/markdown_toolbar.dart';
import 'package:happy_notes/screens/components/note_edit.dart';
import 'package:happy_notes/services/clipboard_service.dart';
import 'package:happy_notes/services/image_service.dart';
import 'package:happy_notes/services/note_tag_service.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:provider/provider.dart';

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
  @override
  Future<Response<dynamic>> getMyTagCloud() async => Response<dynamic>(
        requestOptions: RequestOptions(),
        data: {'successful': true, 'data': []},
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
}
