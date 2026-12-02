class ApiException implements Exception {
  final dynamic apiResult;

  ApiException(this.apiResult);

  int? get errorCode => errorCodeOf(this);

  static int? errorCodeOf(Object error) {
    dynamic result;
    if (error is ApiException) {
      result = error.apiResult;
    } else if (error is Map) {
      result = error;
    } else {
      try {
        result = (error as dynamic).response?.data;
      } catch (_) {
        result = null;
      }
    }

    if (result is! Map) return null;
    final value = result['errorCode'];
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  @override
  String toString() {
    if (apiResult != null && apiResult is Map) {
      final errorCode = apiResult['errorCode'];
      final message = apiResult['message'];
      return '$message ($errorCode)';
    } else {
      return 'ApiException: Invalid API result';
    }
  }
}
