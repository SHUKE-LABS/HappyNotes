import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// A PNG of one pixel.
final List<int> onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// Runs [body] while network images get their bytes from [images].
///
/// A URL that is not in [images] gets status 404.
Future<void> withNetworkImages(
  Map<String, List<int>> images,
  Future<void> Function() body,
) async {
  debugNetworkImageHttpClientProvider = () => _FakeImageHttpClient(images);
  try {
    await body();
  } finally {
    // The test binding checks this before the tear-downs run.
    debugNetworkImageHttpClientProvider = null;
    imageCache.clear();
  }
}

class _FakeImageHttpClient extends Fake implements HttpClient {
  _FakeImageHttpClient(this.images);

  final Map<String, List<int>> images;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _FakeRequest(images[url.toString()]);
}

class _FakeRequest extends Fake implements HttpClientRequest {
  _FakeRequest(this.bytes);

  final List<int>? bytes;

  @override
  Future<HttpClientResponse> close() async => _FakeResponse(bytes);
}

class _FakeResponse extends StreamView<List<int>> implements HttpClientResponse {
  _FakeResponse(this.bytes) : super(Stream.value(bytes ?? const []));

  final List<int>? bytes;

  @override
  int get statusCode => bytes == null ? HttpStatus.notFound : HttpStatus.ok;

  @override
  int get contentLength => bytes?.length ?? 0;

  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
