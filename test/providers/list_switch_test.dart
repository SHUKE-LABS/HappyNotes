import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/providers/note_list_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';

import '../test_helpers/fake_list_server.dart';
import '../test_helpers/fake_notes_server.dart';
import '../test_helpers/seq_logger_setup.dart';

typedef _Load = Future<void> Function(String name, int page);

final Map<String, (NoteListProvider, _Load) Function(FakeListServer)> _providers = {
  'TagNotesProvider': (server) {
    final provider = TagNotesProvider(server);
    return (provider, provider.loadTagNotes);
  },
  'SearchProvider': (server) {
    final provider = SearchProvider(server);
    return (provider, provider.searchNotes);
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final entry in _providers.entries) {
    group('${entry.key} list switch', () {
      late FakeListServer server;
      late NoteListProvider provider;
      late _Load load;

      /// The note on both lists, which `bbb` has with newer content.
      const sharedId = 101;

      setUp(() {
        setupSeqLoggerForTesting();
        AppConfig.setConfigValue(AppConstants.pageSize, '10');
        server = FakeListServer({
          'aaa': [for (var id = 101; id <= 125; id++) fakeNote(id)],
          'bbb': [fakeNote(sharedId, content: 'newer'), fakeNote(201)],
        });
        (provider, load) = entry.value(server);
      });

      tearDown(() {
        provider.dispose();
        AppConfig.clearConfigOverrides();
      });

      List<String> contents() => provider.notes.map((note) => note.content).toList();

      for (final fails in [false, true]) {
        test('sign-out drops a late ${fails ? 'error' : 'response'}', () async {
          final hold = server.holdLists['aaa'] = Completer<void>();
          if (fails) server.failingLists.add('aaa');
          final loading = load('aaa', 1);

          provider.clearNotesCache();
          hold.complete();
          await loading;

          expect(provider.notes, isEmpty);
          expect(provider.totalPages, 1);
          expect(provider.error, isNull);
          expect(provider.isLoading, isFalse);
        });

        test(
            'a late ${fails ? 'error' : 'response'} leaves the next list '
            'loading', () async {
          final holdOld = server.holdLists['aaa'] = Completer<void>();
          final holdNew = server.holdLists['bbb'] = Completer<void>();
          if (fails) server.failingLists.add('aaa');
          final oldLoad = load('aaa', 1);
          final newLoad = load('bbb', 1);
          expect(server.listRequests, ['aaa/1', 'bbb/1']);

          holdOld.complete();
          await oldLoad;
          expect(provider.isLoading, isTrue);
          expect(provider.error, isNull);
          expect(provider.notes, isEmpty);

          holdNew.complete();
          await newLoad;
          expect(provider.isLoading, isFalse);
          expect(contents(), ['newer', 'note 201']);
        });
      }

      test('a late failed delete leaves the next list alone', () async {
        await load('aaa', 1);
        server.rejectChanges = true;
        final hold = server.holdDelete = Completer<void>();
        final delete = provider.deleteNote(sharedId);
        await load('bbb', 1);

        hold.complete();

        expect((await delete).isError, isTrue);
        expect(contents(), ['newer', 'note 201']);
        expect(provider.totalPages, 1);
      });

      test('a late failed privacy change leaves the next list alone', () async {
        await load('aaa', 1);
        server.rejectChanges = true;
        final hold = server.holdPrivacy = Completer<void>();
        final change = provider.setNotePrivacy(sharedId, true);
        await load('bbb', 1);
        var notified = 0;
        provider.addListener(() => notified++);

        hold.complete();

        expect((await change).isError, isTrue);
        expect(contents(), ['newer', 'note 201']);
        expect(notified, 0);
      });
    });
  }
}
