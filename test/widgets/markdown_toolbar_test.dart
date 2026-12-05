import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/screens/components/markdown_toolbar.dart';
import 'package:happy_notes/theme/happy_theme.dart';

void main() {
  Future<void> pumpToolbar(
    WidgetTester tester, {
    required TextEditingController textController,
    required UndoHistoryController undoController,
    required FocusNode focusNode,
    bool isSmallScreen = false,
    bool isSaving = false,
    bool isUploading = false,
    VoidCallback? onSave,
    VoidCallback? onTogglePrivate,
    ValueChanged<String>? onChanged,
    VoidCallback? onPaste,
    VoidCallback? onImageUpload,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: Scaffold(
          body: Focus(
            focusNode: focusNode,
            child: SizedBox(
              height: isSmallScreen ? 36 : 40,
              child: MarkdownToolbar(
                textController: textController,
                undoController: undoController,
                focusNode: focusNode,
                onChanged: onChanged ?? (_) {},
                isMarkdown: true,
                onToggleMarkdown: () {},
                onTagPressed: () {},
                onPaste: onPaste,
                onImageUpload: onImageUpload,
                isUploading: isUploading,
                isSmallScreen: isSmallScreen,
                isPrivate: true,
                onTogglePrivate: onTogglePrivate,
                onSave: onSave,
                isSaving: isSaving,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('keeps markdown actions and refocuses the editor',
      (tester) async {
    final textController = TextEditingController(text: 'text');
    final undoController = UndoHistoryController();
    final focusNode = FocusNode();
    var pasteCount = 0;
    var imageCount = 0;

    addTearDown(() {
      textController.dispose();
      undoController.dispose();
      focusNode.dispose();
    });

    await pumpToolbar(
      tester,
      textController: textController,
      undoController: undoController,
      focusNode: focusNode,
      onPaste: () => pasteCount++,
      onImageUpload: () => imageCount++,
    );
    focusNode.requestFocus();
    await tester.pump();

    const labels = [
      'Markdown',
      'Tag',
      'Bold',
      'Paste',
      'Add image',
      'Link',
      'Heading',
      'Inline code',
      'Code block',
      'Quote',
      'Horizontal rule',
      'Italic',
      'Strikethrough',
      'Numbered list',
      'Bullet list',
      'Undo',
      'Redo',
    ];

    for (final label in labels) {
      final button = find.byTooltip(label);
      expect(button, findsOneWidget, reason: 'missing toolbar button: $label');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(focusNode.hasFocus, isTrue, reason: 'lost focus after $label');
    }

    expect(pasteCount, 1);
    expect(imageCount, 1);
  });

  testWidgets('uses compact geometry and keeps trailing save controls',
      (tester) async {
    final textController = TextEditingController();
    final undoController = UndoHistoryController();
    final focusNode = FocusNode();
    var saveCount = 0;
    var privacyCount = 0;

    addTearDown(() {
      textController.dispose();
      undoController.dispose();
      focusNode.dispose();
    });

    await pumpToolbar(
      tester,
      textController: textController,
      undoController: undoController,
      focusNode: focusNode,
      isSmallScreen: true,
      onSave: () => saveCount++,
      onTogglePrivate: () => privacyCount++,
    );

    expect(tester.getSize(find.byType(MarkdownToolbar)).height, 36);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.format_bold)).size,
      18,
    );
    expect(find.byKey(const ValueKey<String>('e2e-note-save')), findsOneWidget);
    expect(find.byIcon(Icons.lock), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-privacy')));
    await tester.tap(find.byKey(const ValueKey<String>('e2e-note-save')));
    expect(privacyCount, 1);
    expect(saveCount, 1);
  });

  testWidgets('disables save, privacy, and unavailable undo while busy',
      (tester) async {
    final textController = TextEditingController();
    final undoController = UndoHistoryController();
    final focusNode = FocusNode();

    addTearDown(() {
      textController.dispose();
      undoController.dispose();
      focusNode.dispose();
    });

    await pumpToolbar(
      tester,
      textController: textController,
      undoController: undoController,
      focusNode: focusNode,
      isSaving: true,
      onSave: () {},
      onTogglePrivate: () {},
    );

    expect(
        tester
            .widget<InkWell>(find.byKey(
              const ValueKey<String>('e2e-note-save'),
            ))
            .onTap,
        isNull);
    expect(
        tester
            .widget<InkWell>(find.byKey(
              const ValueKey<String>('e2e-note-privacy'),
            ))
            .onTap,
        isNull);
    expect(
        tester
            .widget<InkWell>(find.descendant(
              of: find.byTooltip('Undo'),
              matching: find.byType(InkWell),
            ))
            .onTap,
        isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
