import 'package:dio/dio.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/foundation.dart'; // For kIsWeb
import 'package:gal/gal.dart';
import '../app_config.dart';
import '../exceptions/api_exception.dart';
import '../generated/app_localizations.dart';
import '../generated/app_localizations_en.dart';
import '../utils/util.dart';
import 'seq_logger.dart';
import '../apis/file_uploader_api.dart';
import '../dependency_injection.dart';

// Conditional imports for web download functionality
import 'web_download_stub.dart' if (dart.library.html) 'web_download_impl.dart';

class ImageService {
  final FileUploaderApi fileUploaderApi;

  ImageService({FileUploaderApi? fileUploaderApi})
      : fileUploaderApi = fileUploaderApi ?? locator<FileUploaderApi>();

  /// Saves a network image to the device's gallery
  Future<bool> saveImageToGallery(String imageUrl) async {
    try {
      if (kIsWeb) {
        // Web: Download directly from the image source without API call
        return downloadImageOnWeb(null, imageUrl);
      } else {
        // Mobile: Download image bytes and save to gallery
        final response = await Dio().get(
          imageUrl,
          options: Options(responseType: ResponseType.bytes),
        );
        final imageBytes = Uint8List.fromList(response.data);

        if (!await Gal.hasAccess()) {
          await Gal.requestAccess();
        }
        await Gal.putImageBytes(imageBytes);
        return true;
      }
    } catch (e) {
      SeqLogger.severe('Failed to save image to gallery', e);
      return false;
    }
  }

  Future<MultipartFile?> compressImageIfNeeded(
      Uint8List imageBytes, String filename) async {
    if (Util.isImageCompressionSupported()) {
      Uint8List? compressedImageBytes = await Util.compressImage(
        imageBytes,
        CompressFormat.jpeg,
        maxPixel: AppConfig.imageMaxDimension,
      );
      if (compressedImageBytes != null) {
        return MultipartFile.fromBytes(compressedImageBytes,
            filename: filename);
      }
    }
    return MultipartFile.fromBytes(imageBytes, filename: filename);
  }

  Future<MultipartFile?> pickImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final bytes = await image.readAsBytes();
      return compressImageIfNeeded(bytes, image.name);
    }
    return null;
  }

  Future<void> uploadImage(
    MultipartFile imageFile,
    Function(String) onSuccess,
    Function(String) onError, {
    AppLocalizations? localizations,
  }) async {
    final l10n = localizations ?? AppLocalizationsEn();
    try {
      final response = await fileUploaderApi.upload(imageFile);
      if (_isSuccessfulUpload(response)) {
        var img = response.data['data'];
        var text =
            '![image](${AppConfig.imgBaseUrl}/${AppConfig.defaultDisplayImageWidth}${img['path']}${img['md5']}${img['fileExt']})';
        onSuccess(text);
      } else {
        final entitlementError = _entitlementError(response.data);
        if (entitlementError != null) throw entitlementError;
        _logUploadFailure(response);
        onError(_uploadErrorMessage(response, l10n));
      }
    } catch (e, stackTrace) {
      final entitlementError = _entitlementError(e);
      if (entitlementError != null) throw entitlementError;
      _logUploadFailure(e, stackTrace: stackTrace);
      onError(_uploadErrorMessage(e, l10n));
    }
  }

  bool _isSuccessfulUpload(Response response) {
    return response.statusCode == 200 &&
        response.data is Map &&
        ApiException.errorCodeOf(response.data as Map) == 0;
  }

  String _uploadErrorMessage(Object error, AppLocalizations l10n) {
    final statusCode = _statusCodeOf(error);
    final errorCode = _uploadErrorCodeOf(error);

    if (_isConnectionFailure(error)) {
      return l10n.imageUploadConnectionFailed;
    }
    if (statusCode == 413 || errorCode == 9113) {
      return l10n.imageUploadTooLarge;
    }
    if (statusCode == 401) {
      return l10n.imageUploadSessionExpired;
    }

    final serverMessage = _serverMessageOf(error);
    if (serverMessage != null) {
      return l10n.imageUploadFailed(serverMessage);
    }
    return l10n.imageUploadGenericFailure;
  }

  bool _isConnectionFailure(Object error) {
    if (error is! DioException || error.response != null) return false;

    switch (error.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return true;
      case DioExceptionType.unknown:
        final details = error.error?.toString().toLowerCase() ?? '';
        return kIsWeb || details.contains('xmlhttprequest');
      default:
        return false;
    }
  }

  int? _statusCodeOf(Object error) {
    if (error is Response) return error.statusCode;
    if (error is DioException) return error.response?.statusCode;
    return null;
  }

  int? _uploadErrorCodeOf(Object error) {
    final data = _responseDataOf(error);
    return data is Map ? ApiException.errorCodeOf(data) : null;
  }

  Object? _responseDataOf(Object error) {
    if (error is Response) return error.data;
    if (error is DioException) return error.response?.data;
    if (error is ApiException) return error.apiResult;
    if (error is Map) return error;
    return null;
  }

  String? _serverMessageOf(Object error) {
    final data = _responseDataOf(error);
    if (data is String && data.trim().isNotEmpty) return data.trim();
    if (data is! Map) return null;

    for (final key in const ['msg', 'message', 'errorMessage']) {
      final message = data[key]?.toString().trim();
      if (message != null && message.isNotEmpty) return message;
    }
    return null;
  }

  void _logUploadFailure(Object error, {StackTrace? stackTrace}) {
    final statusCode = _statusCodeOf(error);
    final errorCode = _uploadErrorCodeOf(error);
    final dioType = error is DioException ? error.type.name : 'none';
    SeqLogger.warning(
      'Image upload failed (statusCode=$statusCode, '
      'errorCode=$errorCode, dioType=$dioType)',
      error,
      stackTrace,
    );
  }

  ApiException? _entitlementError(Object? error) {
    if (error == null) return null;
    if (ApiException.errorCodeOf(error) != 110) return null;
    if (error is ApiException) return error;

    dynamic result;
    if (error is DioException) {
      result = error.response?.data;
    } else {
      result = error;
    }
    if (result is Map) {
      return ApiException(Map<String, dynamic>.from(result));
    }
    return ApiException({
      'successful': false,
      'errorCode': 110,
      'message': 'An active entitlement is required for this action.',
    });
  }

  Future<void> uploadClipboardImage(
    Uint8List imageBytes,
    Function(String) onSuccess,
    Function(String) onError, {
    AppLocalizations? localizations,
  }) async {
    final filename = 'image_${DateTime.now().millisecondsSinceEpoch}.jpeg';
    final imageFile = await compressImageIfNeeded(imageBytes, filename);
    if (imageFile == null) {
      SeqLogger.warning('Image compression failed or returned null');
      onError('Failed to process image from clipboard.');
      return;
    }

    await uploadImage(
      imageFile,
      onSuccess,
      onError,
      localizations: localizations,
    );
  }
}
