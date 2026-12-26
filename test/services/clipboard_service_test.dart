import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/services/clipboard_service.dart';

import '../test_helpers/seq_logger_setup.dart';

class FakeClipboardPlatformAdapter implements ClipboardPlatformAdapter {
  ClipboardReaderHandle? nextReader;

  @override
  Future<ClipboardReaderHandle?> readClipboard() async {
    return nextReader;
  }
}

class FakeClipboardReaderHandle implements ClipboardReaderHandle {
  FakeClipboardReaderHandle({
    this.html,
    this.text,
    this.imageBytes,
  });

  final String? html;
  final String? text;
  final Uint8List? imageBytes;

  @override
  Future<String?> readHtml() async => html;

  @override
  Future<Uint8List?> readImage() async => imageBytes;

  @override
  Future<String?> readText() async => text;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ClipboardService', () {
    late FakeClipboardPlatformAdapter adapter;
    late ClipboardService service;

    setUp(() {
      adapter = FakeClipboardPlatformAdapter();
      service = ClipboardService(platformAdapter: adapter);
    });

    test('returns normalized html and text values', () async {
      adapter.nextReader = FakeClipboardReaderHandle(
        html: '  <p>Hello</p>  ',
        text: '  Hello  ',
        imageBytes: Uint8List.fromList(<int>[1, 2, 3]),
      );

      final content = await service.readClipboardContent();

      expect(content.html, '<p>Hello</p>');
      expect(content.text, 'Hello');
      expect(content.imageBytes, Uint8List.fromList(<int>[1, 2, 3]));
    });

    test('loads image bytes when text and html are unavailable', () async {
      final bytes = Uint8List.fromList(<int>[1, 2, 3]);
      adapter.nextReader = FakeClipboardReaderHandle(imageBytes: bytes);

      final content = await service.readClipboardContent();

      expect(content.text, isNull);
      expect(content.html, isNull);
      expect(content.imageBytes, bytes);
    });

    test('returns unavailable message when clipboard reader is missing',
        () async {
      adapter.nextReader = null;

      final content = await service.readClipboardContent();

      expect(content.text, isNull);
      expect(content.html, isNull);
      expect(content.imageBytes, isNull);
      expect(content.unavailableReason, isNotNull);
      expect(content.unavailableMessage, isNull);
    });

    test('still loads image bytes when html content exists', () async {
      adapter.nextReader = FakeClipboardReaderHandle(
        html: '<p>Hello</p>',
        imageBytes: Uint8List.fromList(<int>[1, 2, 3]),
      );

      final content = await service.readClipboardContent();

      expect(content.html, '<p>Hello</p>');
      expect(content.imageBytes, Uint8List.fromList(<int>[1, 2, 3]));
    });
  });

  group('system paste control', () {
    const channel = MethodChannel(ClipboardService.pasteControlId);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late int queries;

    setUpAll(setupSeqLoggerForTesting);

    void answer(Object? Function() reply) {
      queries = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'isSupported');
        queries++;
        return reply();
      });
    }

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });

    for (final supported in [true, false]) {
      test('reports $supported when iOS answers $supported', () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        answer(() => supported);
        final service = ClipboardService();

        await service.initialize();

        expect(service.hasSystemPasteControl, supported);
      });
    }

    test('is unavailable when the native check fails', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      answer(() => throw PlatformException(code: 'failed'));
      final service = ClipboardService();

      await service.initialize();

      expect(service.hasSystemPasteControl, isFalse);
    });

    test('is not queried outside iOS', () async {
      for (final platform in [TargetPlatform.android, TargetPlatform.macOS]) {
        debugDefaultTargetPlatformOverride = platform;
        answer(() => true);
        final service = ClipboardService();

        await service.initialize();

        expect(service.hasSystemPasteControl, isFalse, reason: '$platform');
        expect(queries, 0, reason: '$platform');
      }
    });

    test('converts and normalizes the native payload', () {
      final content = ClipboardService.contentFromPasteControl({
        'text': '  Hello  ',
        'html': ' <p>Hello</p> ',
        'image': Uint8List.fromList([1, 2, 3]),
      });

      expect(content.text, 'Hello');
      expect(content.html, '<p>Hello</p>');
      expect(content.imageBytes, [1, 2, 3]);
    });

    test('converts an empty native payload to empty content', () {
      final content = ClipboardService.contentFromPasteControl({'text': ' '});

      expect(content.text, isNull);
      expect(content.html, isNull);
      expect(content.imageBytes, isNull);
    });
  });
}
