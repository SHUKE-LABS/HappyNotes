import 'package:flutter/foundation.dart';
import 'package:happy_notes/services/seq_logger.dart'; // Import ChangeNotifier
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/providers/auth_provider.dart';

class ProfileController extends ChangeNotifier {
  static const int passwordAlreadySetErrorCode = 122;

  final AccountApi _accountApi;
  final AuthProvider? _authProvider;

  // State variables
  User? _currentUser;
  bool _isLoading = true;
  String? _errorMessage;

  // Getters for UI to access state
  User? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  // Constructor - Fetch user info immediately
  // [changePassword] needs an [authProvider].
  ProfileController({AccountApi? accountApi, AuthProvider? authProvider})
      : _accountApi = accountApi ?? AccountApi(),
        _authProvider = authProvider {
    fetchUserInfo();
  }

  Future<void> fetchUserInfo() async {
    _isLoading = true;
    _errorMessage = null; // Clear previous errors
    notifyListeners(); // Notify UI about loading start

    try {
      final user = await _accountApi.getMyInformation();
      _currentUser = user;
    } catch (e) {
      // Improve error handling - maybe log the error or show a user-friendly message
      SeqLogger.severe("Error fetching user info: $e"); // Use debugPrint
      _errorMessage = "Failed to load profile information.";
    } finally {
      _isLoading = false;
      notifyListeners(); // Notify UI about loading end and state changes
    }
  }

  Future<bool> changePassword(
      String currentPassword, String newPassword) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    bool success = false;
    try {
      await _authProvider!.changePassword(currentPassword, newPassword);
      // Optionally re-fetch user info or assume success
      // _errorMessage should only be set on failure
      success = true;
    } catch (e) {
      SeqLogger.severe("Error changing password: $e");
      // Attempt to parse specific error messages from API if possible
      _errorMessage =
          "Failed to change password. Please check current password.";
      success = false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    return success;
  }

  /// Sets the first password of the loaded user, confirmed by a fresh Google or
  /// Apple [idToken]. Throws when that fails.
  Future<void> setPassword(String newPassword, String idToken) async {
    try {
      await _accountApi.setPassword(newPassword, idToken);
    } catch (e) {
      SeqLogger.severe('Error setting password: $e');
      if (ApiException.errorCodeOf(e) == passwordAlreadySetErrorCode) {
        _markPasswordSet();
      }
      rethrow;
    }
    _markPasswordSet();
  }

  void _markPasswordSet() {
    _currentUser?.hasPassword = true;
    // The person can leave the profile while the request runs.
    if (hasListeners) notifyListeners();
  }
}
