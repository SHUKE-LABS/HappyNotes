import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/controllers/tag_cloud_controller.dart';
import 'package:happy_notes/screens/home_page/home_page.dart';
import 'package:happy_notes/widgets/state_message.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/fake_notes_server.dart';
import '../test_helpers/seq_logger_setup.dart';

class _FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  bool isAuthenticated = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTagCloudController extends Fake implements TagCloudController {}

/// Answers changed-since requests from its own notes, unlike the base fake.
class _ChangeServer extends FakeNotesServer {
  _ChangeServer(super.count);

  static const int probePageSize = 20;

  /// The `since` value of every changed-since request, whatever its purpose.
  final List<int> changedSinceRequests = [];

  /// The `since` value of every probe. A refresh asks for larger pages.
  final List<int> probes = [];
  bool failProbes = false;

  /// Holds the next probe response back.
  Completer<void>? holdProbe;

  void addRemoteNote() => notes.add(fakeNote(notes.length + 1));

  void clearRequests() {
    pageRequests.clear();
    changedSinceRequests.clear();
    probes.clear();
  }

  @override
  Future<NotesResult> myChangedSince(int since, int pageSize, int pageNumber) async {
    changedSinceRequests.add(since);
    if (pageSize == probePageSize) {
      probes.add(since);
      await holdProbe?.future;
      if (failProbes) throw Exception('offline');
    }
    final changed = notes.where((note) => note.latestServerTimestamp >= since).toList();
    return NotesResult(changed.skip((pageNumber - 1) * pageSize).take(pageSize).toList(), changed.length);
  }
}

void main() {
  late _ChangeServer server;
  late _FakeAuthProvider auth;
  late NotesProvider home;
  late DateTime now;

  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  setUp(() {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues({});
    AppConfig.setConfigValue(AppConstants.pageSize, '10');
    UserSession().id = fakeUserId;
    UserSession().userSettings = [
      UserSettings(id: 1, userId: fakeUserId, settingName: AppConstants.pageSize, settingValue: '10'),
    ];
    GetIt.instance.registerFactory<TagCloudController>(_FakeTagCloudController.new);
    now = DateTime(2026);
  });

  tearDown(() async {
    home.dispose();
    auth.dispose();
    UserSession().id = null;
    UserSession().userSettings = null;
    AppConfig.clearConfigOverrides();
    await GetIt.instance.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Show Home on the pages an earlier run saved, so launch sends a probe.
  Future<void> launch(WidgetTester tester, {int count = 31}) async {
    server = _ChangeServer(count);
    final earlierRun = NotesProvider(server);
    await earlierRun.ensureInitialData();
    earlierRun.dispose();
    server.clearRequests();

    auth = _FakeAuthProvider();
    home = NotesProvider(server, null, () => now);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<NotesProvider>.value(value: home),
        ],
        child: const MaterialApp(home: HomePage()),
      ),
    );
    await settle(tester);
  }

  /// [launch], then forget its requests and let the probe interval pass.
  Future<void> launchAndWait(WidgetTester tester, {int count = 31}) async {
    await launch(tester, count: count);
    server.clearRequests();
    now = now.add(const Duration(seconds: 61));
  }

  Future<void> resume(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
  }

  final notice = find.text('New notes in the cloud');

  group('Resume on page 1', () {
    testWidgets('shows a new server note after one probe', (tester) async {
      await launchAndWait(tester);
      server.addRemoteNote();

      await resume(tester);

      expect(server.probes, [fakeBaseTime + 32]);
      expect(server.pageRequests, [1]);
      expect(home.notes.first.id, 32);
      expect(find.text('note 32'), findsOneWidget);
      expect(notice, findsNothing);
    });

    testWidgets('sends only the probe when nothing changed', (tester) async {
      await launchAndWait(tester);

      await resume(tester);

      expect(server.changedSinceRequests, [fakeBaseTime + 32]);
      expect(server.pageRequests, isEmpty);
    });

    testWidgets('keeps the list and shows no error when the probe fails', (tester) async {
      await launchAndWait(tester);
      final before = home.notes.map((note) => note.id).toList();
      server
        ..addRemoteNote()
        ..failProbes = true;

      await resume(tester);

      expect(server.probes, hasLength(1));
      expect(server.pageRequests, isEmpty);
      expect(home.notes.map((note) => note.id), before);
      expect(home.listError, isNull);
      expect(find.byType(StateMessage), findsNothing);
      expect(notice, findsNothing);
    });
  });

  testWidgets('Resume on page 2 stays there and shows the notice', (tester) async {
    await launchAndWait(tester);
    await home.loadPage(2);
    await settle(tester);
    final before = home.notes.map((note) => note.id).toList();
    server
      ..clearRequests()
      ..addRemoteNote();

    await resume(tester);

    expect(server.probes, hasLength(1));
    expect(server.pageRequests, isEmpty);
    expect(home.currentPage, 2);
    expect(home.notes.map((note) => note.id), before);
    expect(notice, findsOneWidget);
  });

  group('Probe interval', () {
    testWidgets('two resumes within a minute send one probe', (tester) async {
      await launchAndWait(tester);

      await resume(tester);
      now = now.add(const Duration(seconds: 59));
      await resume(tester);
      expect(server.probes, hasLength(1));

      now = now.add(const Duration(seconds: 1));
      await resume(tester);
      expect(server.probes, hasLength(2));
    });

    testWidgets('a resume within a minute of the launch probe sends none', (tester) async {
      await launch(tester);
      expect(server.probes, hasLength(1));

      now = now.add(const Duration(seconds: 59));
      await resume(tester);

      expect(server.probes, hasLength(1));
      expect(server.pageRequests, isEmpty);
    });
  });

  group('No probe while Home', () {
    testWidgets('loads a page', (tester) async {
      await launchAndWait(tester);
      server.holdPages = Completer<void>();
      final load = home.loadPage(2);

      await resume(tester);
      expect(home.isLoadingList, isTrue);
      expect(server.probes, isEmpty);

      server.holdPages!.complete();
      await load;
    });

    testWidgets('refreshes', (tester) async {
      await launchAndWait(tester);
      server.holdPages = Completer<void>();
      final refresh = home.refreshFromServer();

      await resume(tester);
      expect(home.isRefreshingVisibleNotes, isTrue);
      expect(server.probes, isEmpty);

      server.holdPages!.complete();
      await refresh;
    });

    testWidgets('waits for an earlier probe', (tester) async {
      await launchAndWait(tester);
      final held = server.holdProbe = Completer<void>();
      await resume(tester);
      expect(server.probes, hasLength(1));

      now = now.add(const Duration(minutes: 2));
      await resume(tester);
      expect(server.probes, hasLength(1));

      held.complete();
      await settle(tester);
      await resume(tester);
      expect(server.probes, hasLength(2));
    });

    testWidgets('waits for its own probe when one from an older session ends', (tester) async {
      await launchAndWait(tester);
      final older = server.holdProbe = Completer<void>();
      await resume(tester);

      home.clearNotesCache();
      final newer = server.holdProbe = Completer<void>();
      await home.ensureInitialData();
      await settle(tester);
      expect(server.probes, hasLength(2));

      older.complete();
      await settle(tester);
      now = now.add(const Duration(minutes: 2));
      await resume(tester);
      expect(server.probes, hasLength(2));

      newer.complete();
      await settle(tester);
    });
  });

  testWidgets('Resume with an empty list loads page 1', (tester) async {
    await launchAndWait(tester, count: 0);
    expect(home.notes, isEmpty);
    server.addRemoteNote();

    await resume(tester);

    expect(server.pageRequests, [1]);
    expect(server.changedSinceRequests, isEmpty);
    expect(find.text('note 1'), findsOneWidget);
  });

  for (final count in [0, 31]) {
    testWidgets('Resume without a signed-in user sends nothing, with $count notes shown', (tester) async {
      await launchAndWait(tester, count: count);
      auth.isAuthenticated = false;
      UserSession().id = null;

      await resume(tester);

      expect(server.changedSinceRequests, isEmpty);
      expect(server.pageRequests, isEmpty);
    });
  }

  testWidgets('Resume sends nothing while the session has no user yet', (tester) async {
    await launchAndWait(tester);
    UserSession().id = null;

    await resume(tester);

    expect(server.changedSinceRequests, isEmpty);
    expect(server.pageRequests, isEmpty);
  });
}
