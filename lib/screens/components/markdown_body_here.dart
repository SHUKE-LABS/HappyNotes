import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_selectionarea/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher_string.dart';
import 'markdown/code_element_builder.dart';
import 'markdown/image_builder.dart';
import 'markdown/image_gallery_syntax.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

class MarkdownBodyHere extends StatefulWidget {
  final String data;
  final bool isPrivate;
  final ImageProvider<Object> Function(String)? imageProviderFactory;

  const MarkdownBodyHere({
    super.key,
    required this.data,
    this.isPrivate = false, // Default to non-private
    this.imageProviderFactory,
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
    const imageGallerySyntax = ImageGallerySyntax();
    final imageSources = _collectImageSources(widget.data, imageGallerySyntax);
    final imageBuilder = ImageBuilder(
      context,
      imageSources,
      imageProviderFactory: widget.imageProviderFactory,
    );

    final markdownBody = MarkdownBody(
      data: widget.data,
      blockSyntaxes: const [imageGallerySyntax],
      builders: <String, MarkdownElementBuilder>{
        'code': CodeElementBuilder(codeColor: colors.codeForeground),
        'img': imageBuilder,
        'gallery': imageBuilder,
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

List<String> _collectImageSources(
  String data,
  ImageGallerySyntax imageGallerySyntax,
) {
  final document = md.Document(
    blockSyntaxes: [imageGallerySyntax],
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  );
  final nodes = document.parseLines(const LineSplitter().convert(data));
  final sources = <String>[];

  void visit(md.Node node) {
    if (node is md.Element &&
        (node.tag == 'img' || node.tag == 'gallery-image')) {
      sources.add(node.attributes['src'] ?? '');
    }
    for (final child in node is md.Element
        ? (node.children ?? const <md.Node>[])
        : const <md.Node>[]) {
      visit(child);
    }
  }

  for (final node in nodes) {
    visit(node);
  }
  return sources;
}
