import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../apis/account_api.dart';
import '../../apis/note_export_api.dart';
import '../../dependency_injection.dart';
import '../../entities/user.dart';
import '../../exceptions/api_exception.dart';
import '../../l10n/localizations.dart';
import '../../services/note_export_service.dart';
import '../../services/seq_logger.dart';
import '../../utils/util.dart';
import 'fresh_sign_in.dart';

/// Exports all the user's notes. Every export first asks for the password or,
/// for an account without one, a new Google or Apple sign-in.
class ExportNotesPage extends StatefulWidget {
  final AccountApi? accountApi;
  final bool isWeb;

  const ExportNotesPage({super.key, this.accountApi, this.isWeb = kIsWeb});

  @override
  State<ExportNotesPage> createState() => _ExportNotesPageState();
}

class _ExportNotesPageState extends State<ExportNotesPage> with FreshSignIn {
  static const int _exportAlreadyRunning = 120;

  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _cancelToken = CancelToken();

  User? _user;
  bool _profileFailed = false;

  @override
  bool get isWeb => widget.isWeb;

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
    if (isBusy || !_formKey.currentState!.validate()) return;
    await runBusy(() async {
      try {
        await _export(ExportConfirmation.password(_passwordController.text));
      } finally {
        if (mounted) _passwordController.clear();
      }
    });
  }

  @override
  Future<void> onFreshSignIn(String idToken) => _export(ExportConfirmation.idToken(idToken));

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
      case invalidIdTokenErrorCode:
        return l10n.signInMismatch;
      case _exportAlreadyRunning:
        return l10n.exportAlreadyRunning;
      case identityNotConfirmedErrorCode:
        return _user!.hasPassword ? l10n.exportWrongPassword : l10n.signInMismatch;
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
            _card(isBusy ? _progress(l10n) : _confirmation(l10n)),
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
    return user.hasPassword ? _passwordForm(l10n) : _signInConfirmation(l10n);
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

  List<Widget> _signInConfirmation(AppLocalizations l10n) =>
      canSignIn ? [Text(l10n.exportConfirmWithSignIn), ...signInButtons()] : [Text(l10n.exportSignInUnavailable)];
}
