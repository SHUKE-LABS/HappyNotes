import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/screens/components/markdown_body_here.dart';
import 'package:happy_notes/screens/components/markdown/image_gallery.dart';

late HttpServer _imageServer;
late Uri _imageServerUri;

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
  setUpAll(() async {
    _imageServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _imageServer.listen((request) async {
      final filename = request.uri.pathSegments.last.split('.').first;
      final dimensions = filename.split('x');
      final width = int.parse(dimensions[0]);
      final height = int.parse(dimensions[1]);
      request.response.headers.contentType = ContentType('image', 'png');
      request.response.add(_pngBytes(width, height));
      await request.response.close();
    });
    _imageServerUri = Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.host,
      port: _imageServer.port,
    );
  });

  tearDownAll(() => _imageServer.close(force: true));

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

  testWidgets('four consecutive images render as one 2x2 gallery',
      (tester) async {
    await tester.pumpWidget(
      _app('''
![one](https://example.com/one.png)
![two](https://example.com/two.png)
![three](https://example.com/three.png)
![four](https://example.com/four.png)

text
'''),
    );
    await tester.pump();

    expect(find.byType(ImageGallery), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(4));
    expect(find.text('text'), findsOneWidget);

    final first = tester.getSize(find.byType(Image).at(0));
    final second = tester.getSize(find.byType(Image).at(1));
    final third = tester.getSize(find.byType(Image).at(2));
    expect(first.width, closeTo(second.width, 0.1));
    expect(first.height, closeTo(third.height, 0.1));
  });

  testWidgets('blank lines between images stay in one gallery', (tester) async {
    await tester.pumpWidget(
      _app('''
![one](https://example.com/one.png)

![two](https://example.com/two.png)

![three](https://example.com/three.png)

![four](https://example.com/four.png)
'''),
    );
    await tester.pump();

    expect(find.byType(ImageGallery), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(4));
  });

  testWidgets('text separates standalone images', (tester) async {
    await tester.pumpWidget(
      _app('''
![one](https://example.com/one.png)
some text
![two](https://example.com/two.png)
'''),
    );
    await tester.pump();

    expect(find.byType(ImageGallery), findsNWidgets(2));
    expect(find.byType(Image), findsNWidgets(2));
    expect(find.text('some text'), findsOneWidget);
  });

  testWidgets('inline and linked images stay on the existing image path',
      (tester) async {
    await tester.pumpWidget(
      _app('''
intro ![inline](https://example.com/inline.png) more

[![linked](https://example.com/linked.png)](https://example.com)
'''),
    );
    await tester.pump();

    expect(find.byType(ImageGallery), findsNothing);
    expect(find.byType(Image), findsNWidgets(2));
  });

  testWidgets('lone images use full width and their natural aspect ratio',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 800));
    await tester.pumpWidget(
      _app('''
![portrait](${_imageUrl(1000, 2000)})

![landscape](${_imageUrl(2000, 1000)})
'''),
    );
    await tester.pumpAndSettle();

    final contentWidth = tester.getSize(find.byType(MarkdownBodyHere)).width;
    final portrait = tester.getSize(find.byType(Image).at(0));
    final landscape = tester.getSize(find.byType(Image).at(1));
    expect(portrait.width, closeTo(contentWidth, 0.1));
    expect(landscape.width, closeTo(contentWidth, 0.1));
    expect(portrait.height, closeTo(400, 0.1));
    expect(landscape.height, closeTo(contentWidth / 2, 0.1));
  });

  testWidgets('nested image-only lines keep the existing image path',
      (tester) async {
    await tester.pumpWidget(
      _app('''
- ![list](https://example.com/list.png)

> ![quote](https://example.com/quote.png)
'''),
    );
    await tester.pump();

    expect(find.byType(ImageGallery), findsNothing);
    expect(find.byType(Image), findsNWidgets(2));
  });

  testWidgets('gallery tile three opens the pager at 3 / 4', (tester) async {
    await tester.pumpWidget(
      _app('''
![one](https://example.com/one.png)
![two](https://example.com/two.png)
![three](https://example.com/three.png)
![four](https://example.com/four.png)
'''),
    );
    await tester.pump();

    await _openImage(tester, 2);

    expect(find.text('3 / 4'), findsOneWidget);
  });
}

String _imageUrl(int width, int height) {
  return _imageServerUri.replace(path: '/${width}x$height.png').toString();
}

Uint8List _pngBytes(int width, int height) {
  final rowLength = width * 4 + 1;
  final raw = Uint8List(rowLength * height);
  final compressed = ZLibCodec().encode(raw);
  final bytes = BytesBuilder()
    ..add(Uint8List.fromList(const [
      0x89,
      0x50,
      0x4e,
      0x47,
      0x0d,
      0x0a,
      0x1a,
      0x0a,
    ]))
    ..add(_pngChunk('IHDR', [
      ..._uint32(width),
      ..._uint32(height),
      8,
      6,
      0,
      0,
      0,
    ]))
    ..add(_pngChunk('IDAT', compressed))
    ..add(_pngChunk('IEND', const []));
  return bytes.takeBytes();
}

Uint8List _pngChunk(String type, List<int> data) {
  final typeBytes = ascii.encode(type);
  final crcInput = <int>[...typeBytes, ...data];
  final bytes = BytesBuilder()
    ..add(_uint32(data.length))
    ..add(typeBytes)
    ..add(data)
    ..add(_uint32(_crc32(crcInput)));
  return bytes.takeBytes();
}

List<int> _uint32(int value) {
  final data = ByteData(4)..setUint32(0, value, Endian.big);
  return data.buffer.asUint8List();
}

int _crc32(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
    }
  }
  return crc ^ 0xffffffff;
}
