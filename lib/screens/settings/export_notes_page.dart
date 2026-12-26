import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../apis/account_api.dart';
import '../../apis/note_export_api.dart';
import '../../dependency_injection.dart';
import '../../entities/user.dart';
import '../../exceptions/api_exception.dart';
import '../../l10n/localizations.dart';
import '../../services/apple_auth_service.dart';
import '../../services/google_auth_service.dart';
import '../../services/note_export_service.dart';
import '../../services/seq_logger.dart';
import '../../utils/util.dart';

/// Exports all the user's notes. Every export first asks for the password or,
/// for an account without one, a new Google or Apple sign-in.
class ExportNotesPage extends StatefulWidget {
  final AccountApi? accountApi;
  final bool isWeb;

  const ExportNotesPage({super.key, this.accountApi, this.isWeb = kIsWeb});

  @override
  State<ExportNotesPage> createState() => _ExportNotesPageState();
}

class _ExportNotesPageState extends State<ExportNotesPage> {
  static const int _invalidIdToken = 109;
  static const int _exportAlreadyRunning = 120;
  static const int _identityNotConfirmed = 121;

  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _cancelToken = CancelToken();
  final _googleAuthService = locator<GoogleAuthService>();
  final _appleAuthService = locator<AppleAuthService>();

  User? _user;
  bool _profileFailed = false;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  @override
  void dispose() {
    _cancelToken.cancel();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadUser() async {
    setState(() => _profileFailed = false);
    try {
      final user = await (widget.accountApi ?? locator<AccountApi>()).getMyInformation();
      if (mounted) setState(() => _user = user);
    } catch (_) {
      if (mounted) setState(() => _profileFailed = true);
    }
  }

  Future<void> _exportWithPassword() async {
    if (_isBusy || !_formKey.currentState!.validate()) return;
    await _runBusy(() async {
      try {
        await _export(ExportConfirmation.password(_passwordController.text));
      } finally {
        if (mounted) _passwordController.clear();
      }
    });
  }

  /// Exports once [signIn] returns an ID token; null means the person closed
  /// the sign-in.
  Future<void> _exportWithSignIn(Future<String?> Function() signIn, String signInFailed) async {
    if (_isBusy) return;
    await _runBusy(() async {
      final String? idToken;
      try {
        idToken = await signIn();
      } catch (_) {
        if (mounted) Util.showError(ScaffoldMessenger.of(context), signInFailed);
        return;
      }
      if (idToken == null || !mounted) return;
      await _export(ExportConfirmation.idToken(idToken));
    });
  }

  Future<void> _runBusy(Future<void> Function() action) async {
    setState(() => _isBusy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _export(ExportConfirmation confirmation) async {
    final center = (context.findRenderObject()! as RenderBox).size.center(Offset.zero);
    try {
      await locator<NoteExportService>().export(
        confirmation,
        cancelToken: _cancelToken,
        shareOrigin: Rect.fromCenter(center: center, width: 1, height: 1),
      );
    } catch (error) {
      if (_cancelToken.isCancelled) return;
      // Only the text: a DioException also holds the request with the password.
      SeqLogger.severe('Note export failed: $error');
      if (mounted) Util.showError(ScaffoldMessenger.of(context), _errorMessage(error));
    }
  }

  String _errorMessage(Object error) {
    final l10n = context.l10n;
    switch (ApiException.errorCodeOf(error)) {
      case _invalidIdToken:
        return l10n.exportSignInMismatch;
      case _exportAlreadyRunning:
        return l10n.exportAlreadyRunning;
      case _identityNotConfirmed:
        return _user!.hasPassword ? l10n.exportWrongPassword : l10n.exportSignInMismatch;
    }
    if (error is DioException && error.response == null) return l10n.serverUnreachable;
    return l10n.exportFailed;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.exportNotes)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _card([Text(l10n.exportNotesPageDescription)]),
            const SizedBox(height: 16),
            _card(_isBusy ? _progress(l10n) : _confirmation(l10n)),
          ],
        ),
      ),
    );
  }

  Widget _card(List<Widget> children) => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );

  List<Widget> _progress(AppLocalizations l10n) => [
        const Center(child: CircularProgressIndicator()),
        const SizedBox(height: 16),
        Text(l10n.exportInProgress, textAlign: TextAlign.center),
      ];

  List<Widget> _confirmation(AppLocalizations l10n) {
    if (_profileFailed) {
      return [
        Text(l10n.failedToLoadProfile, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _loadUser, child: Text(l10n.retry)),
      ];
    }
    final user = _user;
    if (user == null) return const [Center(child: CircularProgressIndicator())];
    return user.hasPassword ? _passwordForm(l10n) : _signInButtons(l10n);
  }

  List<Widget> _passwordForm(AppLocalizations l10n) => [
        Text(l10n.exportConfirmWithPassword),
        const SizedBox(height: 16),
        Form(
          key: _formKey,
          child: TextFormField(
            key: const ValueKey<String>('export-notes-password'),
            controller: _passwordController,
            obscureText: true,
            decoration: InputDecoration(border: const OutlineInputBorder(), labelText: l10n.password),
            validator: (value) => value == null || value.isEmpty ? l10n.pleaseEnterPassword : null,
            onFieldSubmitted: (_) => _exportWithPassword(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const ValueKey<String>('export-notes-submit'),
          onPressed: _exportWithPassword,
          child: Text(l10n.exportNotes),
        ),
      ];

  List<Widget> _signInButtons(AppLocalizations l10n) {
    final google = _googleAuthService.isAvailable;
    final apple = _appleAuthService.isAvailable;
    if (!google && !apple) return [Text(l10n.exportSignInUnavailable)];

    return [
      Text(l10n.exportConfirmWithSignIn),
      if (google) ...[
        const SizedBox(height: 16),
        if (widget.isWeb)
          _googleAuthService.buildWebSignInButton(
            onIdToken: (idToken) => _exportWithSignIn(() async => idToken, l10n.googleSignInFailed),
          )
        else
          ElevatedButton(
            onPressed: () => _exportWithSignIn(_googleAuthService.signInWithButton, l10n.googleSignInFailed),
            child: Text(l10n.signInWithGoogle),
          ),
      ],
      if (apple) ...[
        const SizedBox(height: 16),
        SignInWithAppleButton(
          onPressed: () => _exportWithSignIn(
            () async => (await _appleAuthService.signInWithButton())?.identityToken,
            l10n.appleSignInFailed,
          ),
          text: l10n.signInWithApple,
          iconAlignment: SignInWithAppleIconAlignment.left,
        ),
      ],
    ];
  }
}
