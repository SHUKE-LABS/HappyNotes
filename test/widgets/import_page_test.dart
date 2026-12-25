import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/apis/fanfou_user_account_api.dart';
import 'package:happy_notes/apis/mastodon_user_account_api.dart';
import 'package:happy_notes/apis/note_import_api.dart';
import 'package:happy_notes/entities/fanfou_user_account.dart';
import 'package:happy_notes/entities/mastodon_user_account.dart';
import 'package:happy_notes/models/note_import_progress.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/screens/import/import_page.dart';
import 'package:happy_notes/services/fanfou_user_account_service.dart';
import 'package:happy_notes/services/mastodon_user_account_service.dart';
import 'package:happy_notes/services/note_import_service.dart';
import 'package:provider/provider.dart';

class _FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  _FakeAuthProvider({this.authenticated = true});

  bool authenticated;

  @override
  String? get token => 'test-token';

  @override
  bool get isAuthenticated => authenticated;

  @override
  bool get isLoading => false;

  @override
  String? get error => null;

  @override
  String? get sessionError => null;

  @override
  bool get isInitialized => true;

  @override
  int? get currentUserId => 1;

  @override
  String? get currentUserEmail => 'test@example.com';

  @override
  Future<void> initAuth() async {}

  @override
  Future<bool> login(String username, String password) async => false;

  @override
  Future<bool> register(String username, String email, String password) async =>
      false;

  @override
  Future<bool> signInWithGoogle(String idToken) async => false;

  @override
  Future<bool> signInWithApple({
    required String identityToken,
    required String authorizationCode,
  }) async =>
      false;

  @override
  Future<void> changePassword(
      String currentPassword, String newPassword) async {}

  @override
  Future<bool> deleteAccount({String? password}) async => false;

  @override
  Future<void> logout() async {}

  @override
  Future<void> retryAuth() async {}
}

class _FakeFanfouUserAccountService extends FanfouUserAccountService {
  _FakeFanfouUserAccountService(this.accounts)
      : super(fanfouUserAccountApi: FanfouUserAccountApi());

  final List<FanfouUserAccount> accounts;
  int getAllCalls = 0;

  @override
  Future<List<FanfouUserAccount>> getAll() async {
    getAllCalls++;
    return accounts;
  }
}

class _FakeMastodonUserAccountService extends MastodonUserAccountService {
  _FakeMastodonUserAccountService(this.accounts)
      : super(mastodonUserAccountApi: MastodonUserAccountApi());

  final List<MastodonUserAccount> accounts;
  int getAllCalls = 0;

  @override
  Future<List<MastodonUserAccount>> getAll() async {
    getAllCalls++;
    return accounts;
  }
}

class _FakeNoteImportService extends NoteImportService {
  _FakeNoteImportService({
    this.progress,
    this.progressError,
    this.started,
    this.progressSequence,
  }) : super(noteImportApi: NoteImportApi());

  NoteImportProgress? progress;
  final Object? progressError;
  final NoteImportProgress? started;
  final List<NoteImportProgress?>? progressSequence;
  int _progressSequenceIndex = 0;
  int getProgressCalls = 0;
  int startCalls = 0;
  NoteImportSource? lastSource;
  int? lastAccountId;

  @override
  Future<NoteImportProgress?> getProgress({
    required NoteImportSource source,
    required int accountId,
  }) async {
    getProgressCalls++;
    if (progressError != null) throw progressError!;
    if (progressSequence != null && progressSequence!.isNotEmpty) {
      final index = _progressSequenceIndex < progressSequence!.length
          ? _progressSequenceIndex
          : progressSequence!.length - 1;
      _progressSequenceIndex++;
      return progressSequence![index];
    }
    return progress;
  }

  @override
  Future<NoteImportProgress> start({
    required NoteImportSource source,
    required int accountId,
  }) async {
    startCalls++;
    lastSource = source;
    lastAccountId = accountId;
    return started ?? _makeProgress(NoteImportJobState.running);
  }
}

FanfouUserAccount _fanfouAccount() {
  return FanfouUserAccount(
    id: 42,
    userId: 1,
    syncType: 1,
    status: 1,
    fanfouUserId: 'happy-user',
    statusText: 'Normal',
  );
}

NoteImportProgress _makeProgress(
  NoteImportJobState state, {
  String? lastError,
}) {
  return NoteImportProgress(
    id: 10,
    source: NoteImportSource.fanfou,
    accountId: 42,
    state: state,
    imported: 3,
    skipped: 2,
    failed: 1,
    lastError: lastError,
    createdAt: 100,
    updatedAt: 200,
  );
}

Widget _app({
  required _FakeNoteImportService importService,
  List<FanfouUserAccount>? fanfouAccounts,
  List<MastodonUserAccount>? mastodonAccounts,
  FanfouUserAccountService? fanfouUserAccountService,
  MastodonUserAccountService? mastodonUserAccountService,
  AuthProvider? authProvider,
  Duration pollInterval = const Duration(hours: 1),
}) {
  final effectiveFanfouService = fanfouUserAccountService ??
      _FakeFanfouUserAccountService(
        fanfouAccounts ?? <FanfouUserAccount>[_fanfouAccount()],
      );
  final effectiveMastodonService = mastodonUserAccountService ??
      _FakeMastodonUserAccountService(
        mastodonAccounts ?? const <MastodonUserAccount>[],
      );
  return ChangeNotifierProvider<AuthProvider>.value(
    value: authProvider ?? _FakeAuthProvider(),
    child: MaterialApp(
      home: ImportPage(
        fanfouUserAccountService: effectiveFanfouService,
        mastodonUserAccountService: effectiveMastodonService,
        noteImportService: importService,
        pollInterval: pollInterval,
      ),
    ),
  );
}

void main() {
  testWidgets('shows the no-linked-account state', (tester) async {
    final service = _FakeNoteImportService();
    await tester.pumpWidget(
      _app(importService: service, fanfouAccounts: const <FanfouUserAccount>[]),
    );
    await tester.pumpAndSettle();

    expect(find.text('No linked Fanfou or Mastodon accounts'), findsOneWidget);
    expect(find.text('Import my history'), findsNothing);
    expect(service.getProgressCalls, 0);
  });

  testWidgets('lists linked Fanfou and Mastodon accounts', (tester) async {
    final service = _FakeNoteImportService();
    await tester.pumpWidget(
      _app(
        importService: service,
        mastodonAccounts: <MastodonUserAccount>[
          MastodonUserAccount(
            id: 9,
            userId: 1,
            instanceUrl: 'https://mastodon.social',
            scope: 'read',
            accessToken: 'token',
            tokenType: 'Bearer',
            syncType: 1,
            statusText: 'Normal',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('happy-user'), findsOneWidget);
    expect(find.text('https://mastodon.social'), findsOneWidget);
    expect(find.text('Fanfou'), findsOneWidget);
    expect(find.text('Mastodon'), findsOneWidget);
    expect(find.text('Import my history'), findsNWidgets(2));
  });

  testWidgets('requires confirmation before starting an import',
      (tester) async {
    final service = _FakeNoteImportService(
      started: _makeProgress(NoteImportJobState.running),
    );
    await tester.pumpWidget(_app(importService: service));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('import-start-1:42')));
    await tester.pumpAndSettle();
    expect(find.text('Import history?'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('Photos are re-hosted'),
      ),
      findsOneWidget,
    );
    expect(service.startCalls, 0);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('import-start-1:42')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('import-confirm')));
    await tester.pumpAndSettle();

    expect(service.startCalls, 1);
    expect(service.lastSource, NoteImportSource.fanfou);
    expect(service.lastAccountId, 42);
    expect(find.text('Importing'), findsOneWidget);
  });

  testWidgets('shows login first and loads accounts after signing in',
      (tester) async {
    di.init();
    addTearDown(() async => GetIt.instance.reset());
    final authProvider = _FakeAuthProvider(authenticated: false);
    final fanfouService = _FakeFanfouUserAccountService(
      <FanfouUserAccount>[_fanfouAccount()],
    );
    final mastodonService = _FakeMastodonUserAccountService(
      const <MastodonUserAccount>[],
    );

    await tester.pumpWidget(
      _app(
        importService: _FakeNoteImportService(),
        fanfouUserAccountService: fanfouService,
        mastodonUserAccountService: mastodonService,
        authProvider: authProvider,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('e2e-login-username')),
        findsOneWidget);
    expect(fanfouService.getAllCalls, 0);
    expect(mastodonService.getAllCalls, 0);

    authProvider.authenticated = true;
    authProvider.notifyListeners();
    await tester.pumpAndSettle();

    expect(find.text('happy-user'), findsOneWidget);
    expect(fanfouService.getAllCalls, 1);
    expect(mastodonService.getAllCalls, 1);
  });

  testWidgets('renders progress states and counts from a resumed job',
      (tester) async {
    final service = _FakeNoteImportService(
      progress: _makeProgress(NoteImportJobState.running),
    );
    await tester.pumpWidget(_app(importService: service));
    await tester.pumpAndSettle();

    expect(service.getProgressCalls, 1);
    expect(find.text('Importing'), findsOneWidget);
    expect(find.text('Imported: 3'), findsOneWidget);
    expect(find.text('Skipped: 2'), findsOneWidget);
    expect(find.text('Failed: 1'), findsOneWidget);
  });

  testWidgets('renders the queued state', (tester) async {
    final service = _FakeNoteImportService(
      progress: _makeProgress(NoteImportJobState.pending),
    );
    await tester.pumpWidget(_app(importService: service));
    await tester.pumpAndSettle();
    expect(find.text('Queued'), findsOneWidget);
  });

  testWidgets('renders the completed state', (tester) async {
    final service = _FakeNoteImportService(
      progress: _makeProgress(NoteImportJobState.completed),
    );
    await tester.pumpWidget(_app(importService: service));
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('polls an active job until it completes and then stops',
      (tester) async {
    final service = _FakeNoteImportService(
      progressSequence: <NoteImportProgress?>[
        _makeProgress(NoteImportJobState.running),
        _makeProgress(NoteImportJobState.completed),
      ],
    );
    await tester.pumpWidget(
      _app(
        importService: service,
        pollInterval: const Duration(milliseconds: 10),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Importing'), findsOneWidget);
    expect(service.getProgressCalls, 1);

    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(find.text('Done'), findsOneWidget);
    expect(service.getProgressCalls, 2);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(service.getProgressCalls, 2);
  });

  testWidgets('renders the final error state', (tester) async {
    final service = _FakeNoteImportService(
      progress: _makeProgress(
        NoteImportJobState.failed,
        lastError: 'The provider stopped responding',
      ),
    );
    await tester.pumpWidget(_app(importService: service));
    await tester.pumpAndSettle();

    expect(find.text('Error'), findsOneWidget);
    expect(find.text('The provider stopped responding'), findsOneWidget);
    expect(find.text('Import again'), findsOneWidget);
  });

  testWidgets('renders a progress loading error', (tester) async {
    final service = _FakeNoteImportService(
      progressError: StateError('progress unavailable'),
    );
    await tester.pumpWidget(_app(importService: service));
    await tester.pumpAndSettle();

    expect(find.textContaining('progress unavailable'), findsOneWidget);
  });
}
