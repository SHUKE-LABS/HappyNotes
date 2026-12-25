import 'dart:convert';

import 'package:markdown/markdown.dart' as md;

/// The plain text of a note and its first image, for a short preview.
typedef NotePreview = ({String text, String? imageUrl});

final RegExp _whitespace = RegExp(r'\s+');
final RegExp _htmlComment = RegExp(r'<!--.*?-->', dotAll: true);

/// Elements that sit inside a line of text. All others separate words.
const Set<String> _inlineTags = {'a', 'code', 'del', 'em', 'img', 'input', 'strong', 'sup'};

/// Builds the preview of a note from its [content].
///
/// For markdown, the text has no marks, images, comments or trailing
/// `[source](url)` link. Other notes only have their white space collapsed.
NotePreview notePreview(String content, {required bool isMarkdown}) {
  if (!isMarkdown) return (text: _collapse(content), imageUrl: null);

  final document = md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  );
  final visitor = _PreviewVisitor();
  for (final node in document.parseLines(const LineSplitter().convert(content))) {
    node.accept(visitor);
  }
  return (text: visitor.text, imageUrl: visitor.imageUrl);
}

String _collapse(String text) => text.replaceAll(_whitespace, ' ').trim();

class _PreviewVisitor implements md.NodeVisitor {
  final StringBuffer _buffer = StringBuffer();
  int _codeDepth = 0;

  /// Where the latest link labelled "source" starts and ends in the text.
  ({int start, int end})? _sourceLink;
  int _linkStart = 0;

  String? imageUrl;

  String get text {
    final all = _buffer.toString();
    final source = _sourceLink;
    final endsWithSource = source != null && all.substring(source.end).trim().isEmpty;
    return _collapse(endsWithSource ? all.substring(0, source.start) : all);
  }

  @override
  void visitText(md.Text node) {
    _buffer.write(_codeDepth > 0 ? node.text : node.text.replaceAll(_htmlComment, ' '));
  }

  @override
  bool visitElementBefore(md.Element element) {
    if (element.tag == 'img') {
      final source = element.attributes['src'] ?? '';
      if (source.isNotEmpty) imageUrl ??= source;
      return false;
    }
    if (element.tag == 'code') _codeDepth++;
    if (element.tag == 'a') _linkStart = _buffer.length;
    _separate(element);
    return true;
  }

  @override
  void visitElementAfter(md.Element element) {
    if (element.tag == 'code') _codeDepth--;
    if (element.tag == 'a') {
      final label = _buffer.toString().substring(_linkStart).trim();
      if (label.toLowerCase() == 'source') {
        _sourceLink = (start: _linkStart, end: _buffer.length);
      }
    }
    _separate(element);
  }

  void _separate(md.Element element) {
    if (!_inlineTags.contains(element.tag)) _buffer.write(' ');
  }
}
