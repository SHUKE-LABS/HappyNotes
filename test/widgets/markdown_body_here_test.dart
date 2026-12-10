import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/screens/components/markdown_body_here.dart';

Widget _app(String markdown) {
  return MaterialApp(
    home: Scaffold(
      body: MarkdownBodyHere(data: markdown),
    ),
  );
}

Future<void> _openImage(WidgetTester tester, int index) async {
  await tester.tap(find.byType(Image).at(index));
  await tester.pump();
}

void main() {
  const threeImages = '''
![one](https://example.com/one.png)

![two](https://example.com/two.png)

![three](https://example.com/three.png)
''';

  testWidgets('pages through all note images without wrapping', (tester) async {
    await tester.pumpWidget(_app(threeImages));
    await tester.pump();

    expect(find.byType(Image), findsNWidgets(3));
    await _openImage(tester, 1);

    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
  });

  testWidgets('single-image viewer has no pager chrome', (tester) async {
    await tester.pumpWidget(
      _app('![one](https://example.com/one.png)'),
    );
    await tester.pump();

    await _openImage(tester, 0);

    expect(find.text('1 / 1'), findsNothing);
    expect(find.byIcon(Icons.chevron_left), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  testWidgets('duplicate image URLs keep their occurrence index',
      (tester) async {
    await tester.pumpWidget(
      _app('''
![first](https://example.com/same.png)

![second](https://example.com/same.png)
'''),
    );
    await tester.pump();

    await _openImage(tester, 1);

    expect(find.text('2 / 2'), findsOneWidget);
  });
}
