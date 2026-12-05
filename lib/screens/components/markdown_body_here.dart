import 'package:flutter/material.dart';
import 'package:flutter_markdown_selectionarea/flutter_markdown.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'markdown/code_element_builder.dart';
import 'markdown/image_builder.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

class MarkdownBodyHere extends StatefulWidget {
  final String data;
  final bool isPrivate;

  const MarkdownBodyHere({
    super.key,
    required this.data,
    this.isPrivate = false, // Default to non-private
  });

  @override
  State<StatefulWidget> createState() => MarkdownBodyHereState();
}

class MarkdownBodyHereState extends State<MarkdownBodyHere> {
  @override
  Widget build(BuildContext context) {
    // Define base color based on isPrivate flag
    final colors = happyColors(context);
    final textColor = widget.isPrivate ? colors.muted : colors.ink;
    final bodyStyle = Theme.of(context).textTheme.bodyLarge;
    final colorOnlyStyle = TextStyle(color: textColor);

    final markdownBody = MarkdownBody(
      data: widget.data,
      builders: <String, MarkdownElementBuilder>{
        'code': CodeElementBuilder(codeColor: colors.codeForeground),
        'img': ImageBuilder(context),
      },
      styleSheet: MarkdownStyleSheet(
        // Update all text elements to use the dynamic color
        h1: bodyStyle?.copyWith(fontSize: 20, color: textColor),
        h2: colorOnlyStyle,
        h3: colorOnlyStyle,
        h4: colorOnlyStyle,
        h5: colorOnlyStyle,
        h6: colorOnlyStyle,
        p: bodyStyle?.copyWith(fontSize: 16, height: 1.6, color: textColor),
        code: bodyStyle?.copyWith(
          fontSize: 16,
          height: 1.6,
          color: colors.codeForeground,
          fontFamily: 'Space Mono',
        ),
        codeblockDecoration: BoxDecoration(
          borderRadius: HappyTheme.smallRadius,
          color: colors.codeBackground,
        ),
        // Add other text elements that need color control
        listBullet: colorOnlyStyle,
        strong: colorOnlyStyle,
        em: colorOnlyStyle,
      ),
      onTapLink: (text, url, title) {
        if (url != null) {
          launchUrlString(url);
        }
      },
    );

    // SelectionArea is now handled at the parent level (note list item)
    return markdownBody;
  }
}
