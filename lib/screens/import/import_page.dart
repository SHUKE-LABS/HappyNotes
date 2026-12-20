import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../dependency_injection.dart' as di;
import '../../entities/fanfou_user_account.dart';
import '../../entities/mastodon_user_account.dart';
import '../../l10n/localizations.dart';
import '../../models/note_import_progress.dart';
import '../../providers/auth_provider.dart';
import '../../services/fanfou_user_account_service.dart';
import '../../services/mastodon_user_account_service.dart';
import '../../services/note_import_service.dart';
import '../../theme/happy_colors.dart';
import '../../widgets/state_message.dart';
import '../account/login.dart';

class ImportPage extends StatefulWidget {
  const ImportPage({
    super.key,
    this.fanfouUserAccountService,
    this.mastodonUserAccountService,
    this.noteImportService,
    this.pollInterval = const Duration(seconds: 2),
  });

  final FanfouUserAccountService? fanfouUserAccountService;
  final MastodonUserAccountService? mastodonUserAccountService;
  final NoteImportService? noteImportService;
  final Duration pollInterval;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  late final FanfouUserAccountService _fanfouUserAccountService =
      widget.fanfouUserAccountService ?? di.locator();
  late final MastodonUserAccountService _mastodonUserAccountService =
      widget.mastodonUserAccountService ?? di.locator();
  late final NoteImportService _noteImportService =
      widget.noteImportService ?? di.locator();

  final List<_ImportAccount> _accounts = [];
  final Map<String, _ImportAccountViewState> _accountStates = {};
  Timer? _pollTimer;
  bool _pollInFlight = false;
  bool _loadQueued = false;
  bool _isLoadingAccounts = false;
  String? _loadError;

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _scheduleLoad() {
    if (_loadQueued) return;
    _loadQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!context.read<AuthProvider>().isAuthenticated) {
        _loadQueued = false;
        return;
      }
      unawaited(_loadAccounts());
    });
  }

  void _resetForSignedOut() {
    if (!_loadQueued && _accounts.isEmpty && _accountStates.isEmpty) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    _loadQueued = false;
    _isLoadingAccounts = false;
    _loadError = null;
    _accounts.clear();
    _accountStates.clear();
  }

  Future<void> _loadAccounts() async {
    if (!mounted) return;
    setState(() {
      _isLoadingAccounts = true;
      _loadError = null;
    });

    try {
      final fanfouFuture = _fanfouUserAccountService.getAll();
      final mastodonFuture = _mastodonUserAccountService.getAll();
      final fanfouAccounts = await fanfouFuture;
      final mastodonAccounts = await mastodonFuture;

      final accounts = <_ImportAccount>[
        ...fanfouAccounts.where((account) => account.id != null).map(
              (account) => _ImportAccount.fanfou(account),
            ),
        ...mastodonAccounts.where((account) => account.id != null).map(
              (account) => _ImportAccount.mastodon(account),
            ),
      ];

      if (!mounted) return;
      setState(() {
        _accounts
          ..clear()
          ..addAll(accounts);
        _accountStates
          ..clear()
          ..addEntries(
            accounts.map(
              (account) => MapEntry(
                account.key,
                _ImportAccountViewState(isLoading: true),
              ),
            ),
          );
        _isLoadingAccounts = false;
      });

      await Future.wait(accounts.map(_refreshProgress));
      _updatePolling();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingAccounts = false;
        _loadError = error.toString();
      });
    }
  }

  Future<void> _refreshProgress(_ImportAccount account) async {
    try {
      final progress = await _noteImportService.getProgress(
        source: account.source,
        accountId: account.id,
      );
      if (!mounted) return;
      final viewState = _accountStates[account.key];
      if (viewState == null) return;
      setState(() {
        viewState.progress = progress;
        viewState.error = null;
        viewState.isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      final viewState = _accountStates[account.key];
      if (viewState == null) return;
      setState(() {
        viewState.error = error.toString();
        viewState.isLoading = false;
      });
    }
  }

  void _updatePolling() {
    if (!mounted) return;
    final hasActiveImport = _accountStates.values.any(
      (state) => state.progress?.state.isActive == true,
    );
    if (!hasActiveImport) {
      _pollTimer?.cancel();
      _pollTimer = null;
      return;
    }

    if (_pollTimer == null) {
      final interval = widget.pollInterval <= Duration.zero
          ? const Duration(seconds: 1)
          : widget.pollInterval;
      _pollTimer = Timer.periodic(interval, (_) {
        unawaited(_pollActiveImports());
      });
    }
  }

  Future<void> _pollActiveImports() async {
    if (!mounted || _pollInFlight) return;
    final activeAccounts = _accounts
        .where(
          (account) =>
              _accountStates[account.key]?.progress?.state.isActive == true,
        )
        .toList();
    if (activeAccounts.isEmpty) {
      _updatePolling();
      return;
    }

    _pollInFlight = true;
    try {
      await Future.wait(activeAccounts.map(_refreshProgress));
    } finally {
      _pollInFlight = false;
      _updatePolling();
    }
  }

  Future<void> _startImport(_ImportAccount account) async {
    final confirmed = await _confirmImport();
    if (!confirmed || !mounted) return;

    final viewState = _accountStates[account.key];
    if (viewState == null) return;
    setState(() {
      viewState.isLoading = true;
      viewState.error = null;
    });

    try {
      final progress = await _noteImportService.start(
        source: account.source,
        accountId: account.id,
      );
      if (!mounted) return;
      setState(() {
        viewState.progress = progress;
        viewState.isLoading = false;
        viewState.error = null;
      });
      _updatePolling();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        viewState.isLoading = false;
        viewState.error = error.toString();
      });
    }
  }

  Future<bool> _confirmImport() async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.l10n.confirmImportTitle),
            content: Text(context.l10n.confirmImportMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.l10n.cancel),
              ),
              FilledButton(
                key: const ValueKey<String>('import-confirm'),
                onPressed: () => Navigator.pop(context, true),
                child: Text(context.l10n.confirm),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _retryLoading() async {
    _loadQueued = false;
    _scheduleLoad();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        if (!authProvider.isInitialized || authProvider.isLoading) {
          return _buildSessionLoading(context);
        }
        if (!authProvider.isAuthenticated) {
          _resetForSignedOut();
          return Login(title: context.l10n.login);
        }

        _scheduleLoad();
        return _buildImportPage(context);
      },
    );
  }

  Widget _buildSessionLoading(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.importHistory)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(context.l10n.validatingSession),
          ],
        ),
      ),
    );
  }

  Widget _buildImportPage(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.importHistory),
        actions: [
          IconButton(
            tooltip: l10n.refresh,
            onPressed: _isLoadingAccounts ? null : _retryLoading,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoadingAccounts) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return StateMessage(
        variant: StateMessageVariant.error,
        title: context.l10n.failedToLoadImportAccounts,
        subtitle: _loadError,
        actionLabel: context.l10n.retry,
        onAction: _retryLoading,
      );
    }
    if (_accounts.isEmpty) {
      return StateMessage(
        title: context.l10n.noLinkedImportAccounts,
        subtitle: context.l10n.linkImportAccountHint,
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Text(
          context.l10n.importHistoryDescription,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        Card(
          color: happyColors(context).privateSoft,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(context.l10n.importPrivacyNotice),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          context.l10n.linkedAccounts,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        ..._accounts.map((account) => _buildAccountCard(context, account)),
      ],
    );
  }

  Widget _buildAccountCard(BuildContext context, _ImportAccount account) {
    final l10n = context.l10n;
    final viewState = _accountStates[account.key]!;
    final progress = viewState.progress;
    final importLabel = progress?.state == NoteImportJobState.completed ||
            progress?.state == NoteImportJobState.failed
        ? l10n.importAgain
        : l10n.importMyHistory;
    final accountLabel = account.label(l10n);

    return Card(
      key: ValueKey<String>('import-account-${account.key}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  account.source == NoteImportSource.fanfou
                      ? Icons.alternate_email
                      : Icons.public,
                  color: happyColors(context).accent,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        accountLabel,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text(
                        account.source == NoteImportSource.fanfou
                            ? l10n.fanfou
                            : l10n.mastodon,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (account.statusText != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          account.statusText!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (viewState.isLoading && progress == null) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ],
            if (progress != null) ...[
              const SizedBox(height: 16),
              _buildProgress(context, progress),
            ],
            if (viewState.error != null) ...[
              const SizedBox(height: 12),
              Text(
                viewState.error!,
                style: TextStyle(color: happyColors(context).danger),
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                key: ValueKey<String>('import-start-${account.key}'),
                onPressed:
                    viewState.isLoading || progress?.state.isActive == true
                        ? null
                        : () => _startImport(account),
                child: Text(importLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgress(BuildContext context, NoteImportProgress progress) {
    final l10n = context.l10n;
    final stateLabel = switch (progress.state) {
      NoteImportJobState.pending => l10n.importPending,
      NoteImportJobState.running => l10n.importRunning,
      NoteImportJobState.completed => l10n.importCompleted,
      NoteImportJobState.failed => l10n.importFailed,
    };

    return Column(
      key: ValueKey<String>('import-progress-${progress.accountId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          stateLabel,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            Text('${l10n.imported}: ${progress.imported}'),
            Text('${l10n.skipped}: ${progress.skipped}'),
            Text('${l10n.failed}: ${progress.failed}'),
          ],
        ),
        if (progress.lastError != null) ...[
          const SizedBox(height: 8),
          Text(
            progress.lastError!,
            style: TextStyle(color: happyColors(context).danger),
          ),
        ],
      ],
    );
  }
}

class _ImportAccount {
  const _ImportAccount._({
    required this.source,
    required this.id,
    required this.displayName,
    this.statusText,
  });

  factory _ImportAccount.fanfou(FanfouUserAccount account) {
    return _ImportAccount._(
      source: NoteImportSource.fanfou,
      id: account.id!,
      displayName: account.fanfouUserId,
      statusText: account.statusText,
    );
  }

  factory _ImportAccount.mastodon(MastodonUserAccount account) {
    return _ImportAccount._(
      source: NoteImportSource.mastodon,
      id: account.id!,
      displayName: account.instanceUrl,
      statusText: account.statusText,
    );
  }

  final NoteImportSource source;
  final int id;
  final String? displayName;
  final String? statusText;

  String get key => '${source.value}:$id';

  String label(AppLocalizations l10n) {
    return displayName?.isNotEmpty == true
        ? displayName!
        : source == NoteImportSource.fanfou
            ? l10n.fanfou
            : l10n.mastodon;
  }
}

class _ImportAccountViewState {
  _ImportAccountViewState({this.isLoading = false});

  NoteImportProgress? progress;
  String? error;
  bool isLoading;
}
