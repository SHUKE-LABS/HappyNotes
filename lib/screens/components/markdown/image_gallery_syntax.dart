import 'package:markdown/markdown.dart' as md;

/// Parses top-level runs of standalone Markdown images as one gallery block.
///
/// The gallery is represented by a normal paragraph containing a custom inline
/// element. `flutter_markdown_selectionarea` can build custom inline elements,
/// while it does not expose builders for custom block tags.
class ImageGallerySyntax extends md.BlockSyntax {
  static final _imageLinePattern = RegExp(r'^ {0,3}!\[');
  static final _indentedCodePattern = RegExp(r'^(?: {4}| {0,3}\t)');
  static final _whitespacePattern = RegExp(r'^\s*$');

  const ImageGallerySyntax();

  @override
  RegExp get pattern => _imageLinePattern;

  @override
  bool canParse(md.BlockParser parser) {
    if (parser.isDone || parser.parentSyntax != null) {
      return false;
    }
    return _imagesOnLine(parser.document, parser.current.content) != null;
  }

  @override
  md.Node parse(md.BlockParser parser) {
    final images = <md.Element>[];

    while (!parser.isDone) {
      final lineImages = _imagesOnLine(parser.document, parser.current.content);
      if (lineImages != null) {
        images.addAll(lineImages);
        parser.advance();
        continue;
      }

      if (parser.current.isBlankLine && _nextNonBlankLineIsImage(parser)) {
        parser.advance();
        continue;
      }
      break;
    }

    final galleryImages = <md.Node>[
      for (final image in images)
        (md.Element.empty('gallery-image')
          ..attributes.addAll(image.attributes)),
    ];
    return md.Element('p', <md.Node>[
      md.Element('gallery', galleryImages),
    ]);
  }

  List<md.Element>? _imagesOnLine(md.Document document, String line) {
    // Do not steal indented code blocks. The cheap prefix check also avoids
    // invoking the inline parser for the vast majority of block lines.
    if (_indentedCodePattern.hasMatch(line)) {
      return null;
    }

    final candidate = line.trim();
    if (!candidate.startsWith('![')) {
      return null;
    }

    final nodes = document.parseInline(candidate);
    if (nodes.isEmpty) {
      return null;
    }

    final images = <md.Element>[];
    for (final node in nodes) {
      if (node is md.Element && node.tag == 'img') {
        images.add(node);
      } else if (node is md.Text && _whitespacePattern.hasMatch(node.text)) {
        continue;
      } else {
        // Text, links, and any other inline element mean this is not a
        // standalone image line.
        return null;
      }
    }
    return images.isEmpty ? null : images;
  }

  bool _nextNonBlankLineIsImage(md.BlockParser parser) {
    var offset = 1;
    while (true) {
      final line = parser.peek(offset);
      if (line == null) {
        return false;
      }
      if (!line.isBlankLine) {
        return _imagesOnLine(parser.document, line.content) != null;
      }
      offset++;
    }
  }
}
