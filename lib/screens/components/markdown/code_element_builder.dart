import 'package:flutter/material.dart';
import 'package:flutter_markdown_selectionarea/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import '../../../theme/happy_theme.dart';

class CodeElementBuilder extends MarkdownElementBuilder {
  final Color codeColor;

  CodeElementBuilder({Color? codeColor})
      : codeColor = codeColor ?? HappyTheme.codeForeground;

  bool _isMultipleLine(md.Element element) {
    return element.attributes['class'] != null ||
        element.textContent.contains("\n");
  }

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    if (_isMultipleLine(element)) {
      return Container(
        margin: const EdgeInsets.fromLTRB(7, 20, 10, 0),
        width: double.infinity, // Use full available width
        child: Text(
          element.textContent,
          style: preferredStyle,
        ),
      );
    } else {
      // fixing the issue that inline code cannot be selected
      return Container(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 0),
        child: Text(
          element.textContent,
          style: preferredStyle?.copyWith(color: codeColor),
        ),
      );
    }
  }
}
