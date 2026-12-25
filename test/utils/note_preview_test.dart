import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/utils/note_preview.dart';

void main() {
  String markdown(String content) => notePreview(content, isMarkdown: true).text;
  String? image(String content) => notePreview(content, isMarkdown: true).imageUrl;

  group('markdown text', () {
    final cases = <String, (String, String)>{
      'line breaks and runs of spaces': ('one\ntwo  \nthree\n\n\nfour \t  five', 'one two three four five'),
      'headings': ('# Title\ntext\n\nSetext\n===\n### Third', 'Title text Setext Third'),
      'emphasis': ('**bold** *it* __b__ _i_ ~~gone~~ ***x***', 'bold it b i gone x'),
      'emphasis inside a word': ('un**believ**able', 'unbelievable'),
      'quotes': ('> quoted\n> more\n\nafter', 'quoted more after'),
      'lists': ('- one\n- two\n  - nested\n\n1. first\n2. second', 'one two nested first second'),
      'task lists': ('- [x] done\n- [ ] open', 'done open'),
      'code': ('run `flutter test` now\n\n```dart\nfinal a = 1;\n```\nend', 'run flutter test now final a = 1; end'),
      'tables': ('| a | b |\n|---|---|\n| 1 | 2 |', 'a b 1 2'),
      'a link': ('see [the docs](https://example.com/docs) today', 'see the docs today'),
      'a bare URL': ('see https://example.com/a_b_c now', 'see https://example.com/a_b_c now'),
      'tags': ('#tag #my_long_tag\n\ntext #晨跑', '#tag #my_long_tag text #晨跑'),
      'entities and angle brackets': ('a < b &amp; c', 'a < b & c'),
      'empty content': ('', ''),
    };
    cases.forEach((name, value) {
      test(name, () => expect(markdown(value.$1), value.$2));
    });
  });

  group('source link', () {
    test('is removed at the end', () {
      expect(markdown('text [source](https://example.com/a_(b))\n'), 'text');
      expect(markdown('text\n\n- [Source](https://example.com)'), 'text');
      expect(markdown('text [source](https://example.com) <!-- more -->'), 'text');
    });

    test('stays when text follows it or its label has more words', () {
      expect(markdown('a [source](https://example.com) b'), 'a source b');
      expect(markdown('a [Read the source](https://example.com)'), 'a Read the source');
      expect(markdown('the source'), 'the source');
    });
  });

  group('comments', () {
    test('are removed from text', () {
      expect(markdown('before <!-- more --> after'), 'before after');
      expect(markdown('before\n\n<!-- two\nlines -->\n\nafter'), 'before after');
    });

    test('stay in code', () {
      expect(markdown('`<!-- a -->`\n\n```\n<!-- b -->\n```'), '<!-- a --> <!-- b -->');
    });
  });

  group('images', () {
    test('give the first URL and no text', () {
      const content = 'intro ![one](https://example.com/1.png) more\n\n![two](https://example.com/2.png)';
      expect(markdown(content), 'intro more');
      expect(image(content), 'https://example.com/1.png');
    });

    test('of a gallery leave no text', () {
      const content = '![a](https://example.com/1.png)\n![b](https://example.com/2.png)\n\n'
          '![c](https://example.com/3.png)';
      expect(markdown(content), '');
      expect(image(content), 'https://example.com/1.png');
    });

    test('are found in links, lists and quotes', () {
      expect(image('[![a](https://example.com/1.png)](https://example.com)'), 'https://example.com/1.png');
      expect(image('- item\n- ![a](https://example.com/1.png)'), 'https://example.com/1.png');
      expect(image('> ![a](https://example.com/1.png)'), 'https://example.com/1.png');
    });

    test('without a URL are skipped', () {
      expect(image('![]()\n![a](https://example.com/2.png)'), 'https://example.com/2.png');
      expect(image('no image'), isNull);
    });

    test('in code are text', () {
      expect(image('`![a](https://example.com/1.png)`'), isNull);
      expect(markdown('`![a](https://example.com/1.png)`'), '![a](https://example.com/1.png)');
    });
  });

  test('a non-markdown note only has its white space collapsed', () {
    const content = '# not a heading\n\n**stars**  <!-- more -->\n![a](https://example.com/1.png) '
        '[source](https://example.com)\n';
    expect(notePreview(content, isMarkdown: false), (
      text: '# not a heading **stars** <!-- more --> ![a](https://example.com/1.png) [source](https://example.com)',
      imageUrl: null,
    ));
  });
}
