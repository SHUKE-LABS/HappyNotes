import 'package:flutter/foundation.dart';
import 'package:happy_notes/services/seq_logger.dart'; // Import ChangeNotifier
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/providers/auth_provider.dart';

class ProfileController extends ChangeNotifier {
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
}
