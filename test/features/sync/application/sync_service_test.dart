import 'dart:async';
import 'dart:io';

import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/media/data/media_store.dart';
import 'package:flas_/features/sync/application/sync_service.dart';
import 'package:flas_/features/sync/data/pull_pager.dart';
import 'package:flas_/features/sync/data/sync_local_store.dart';
import 'package:flas_/features/sync/data/sync_media_remote.dart';
import 'package:flas_/features/sync/data/sync_remote.dart';
import 'package:flas_/features/sync/domain/sync_exceptions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;

class MockLocal extends Mock implements SyncLocalStore {}

class MockRemote extends Mock implements SyncRemote {}

class MockMedia extends Mock implements MediaStore {}

class MockMediaRemote extends Mock implements SyncMediaRemote {}

void main() {
  late MockLocal local;
  late MockRemote remote;
  late MockMedia media;
  late MockMediaRemote mediaRemote;
  late SyncService service;
  late Directory tmp;
  late List<Object> errors;
  late List<String> log;

  String? storedCursor;
  PullBatch pulled = const PullBatch(decks: [], cards: [], cursor: null);
  Set<String> Function() liveHashes = () => {};
  Set<String> storedLocally = {};

  setUpAll(() {
    registerFallbackValue(File('fallback'));
    registerFallbackValue(<int>[]);
    registerFallbackValue(<Deck>[]);
    registerFallbackValue(<Flashcard>[]);
  });

  Deck deck(String id) => Deck(
    id: id,
    name: id,
    description: null,
    updatedAt: 1,
    deletedAt: null,
    dirty: true,
  );

  Flashcard card(String id) => Flashcard(
    id: id,
    deckId: 'd1',
    position: 0,
    termText: 't',
    termImage: null,
    definitionText: 'd',
    definitionImage: null,
    updatedAt: 1,
    deletedAt: null,
    dirty: true,
  );

  String ids(Object? rows) =>
      (rows as List).map((r) => (r as dynamic).id).join(',');

  MediaFile pendingFile(String hash) {
    final file = File(p.join(tmp.path, hash))..writeAsBytesSync([1]);
    return MediaFile(hash: hash, path: file.path, uploaded: false);
  }

  void pending(List<MediaFile> files) =>
      when(() => media.pendingUploads()).thenAnswer((_) async => files);

  void dirty({List<Deck> decks = const [], List<Flashcard> cards = const []}) {
    when(() => local.dirtyDecks()).thenAnswer((_) async => decks);
    when(() => local.dirtyCards()).thenAnswer((_) async => cards);
  }

  int count(String prefix) => log.where((e) => e.startsWith(prefix)).length;

  SyncService retrying(List<Duration> delays) {
    final s = SyncService(
      local: local,
      remote: remote,
      media: media,
      mediaRemote: mediaRemote,
      onError: errors.add,
      retryDelays: delays,
    );
    addTearDown(s.dispose);
    return s;
  }

  // The user id is read at the start of a run, then again before the push and
  // before the pull.
  void switchAccountAfter(int reads) {
    var n = 0;
    when(() => remote.userId).thenAnswer((_) => ++n <= reads ? 'u1' : 'u2');
  }

  setUp(() {
    local = MockLocal();
    remote = MockRemote();
    media = MockMedia();
    mediaRemote = MockMediaRemote();
    errors = [];
    log = [];
    service = retrying(const []);
    tmp = Directory.systemTemp.createTempSync('sync_service_test_');
    storedCursor = null;
    pulled = const PullBatch(decks: [], cards: [], cursor: null);
    liveHashes = () => {};
    storedLocally = {};

    when(() => remote.isSignedIn).thenReturn(true);
    when(() => remote.userId).thenReturn('u1');
    when(() => local.adoptOwner(any())).thenAnswer((_) async => []);
    when(() => media.pendingUploads()).thenAnswer((_) async => []);
    when(() => local.dirtyDecks()).thenAnswer((_) async => []);
    when(() => local.dirtyCards()).thenAnswer((_) async => []);
    when(() => local.readCursor()).thenAnswer((_) async => storedCursor);
    when(() => local.liveImageHashes()).thenAnswer((_) async => liveHashes());
    when(() => media.file(any())).thenAnswer((i) async {
      final hash = i.positionalArguments[0] as String;
      return storedLocally.contains(hash) ? File(p.join(tmp.path, hash)) : null;
    });

    when(() => mediaRemote.uploadImage(any(), any()))
        .thenAnswer((i) async => log.add('upload:${i.positionalArguments[0]}'));
    when(() => media.markUploaded(any())).thenAnswer(
      (i) async => log.add('markUploaded:${i.positionalArguments[0]}'),
    );
    when(() => remote.pushDecks(any())).thenAnswer(
      (i) async => log.add('pushDecks:${ids(i.positionalArguments[0])}'),
    );
    when(() => remote.pushCards(any())).thenAnswer(
      (i) async => log.add('pushCards:${ids(i.positionalArguments[0])}'),
    );
    when(
      () => local.markClean(
        decks: any(named: 'decks'),
        cards: any(named: 'cards'),
      ),
    ).thenAnswer(
      (i) async => log.add(
        'markClean:${ids(i.namedArguments[#decks])}'
        '|${ids(i.namedArguments[#cards])}',
      ),
    );
    when(() => remote.pull(any<String?>())).thenAnswer((i) async {
      log.add('pull:${i.positionalArguments[0]}');
      return pulled;
    });
    when(
      () => local.applyPull(
        decks: any(named: 'decks'),
        cards: any(named: 'cards'),
        cursor: any<String?>(named: 'cursor'),
      ),
    ).thenAnswer(
      (i) async => log.add('applyPull:${i.namedArguments[#cursor]}'),
    );
    when(() => mediaRemote.downloadImage(any())).thenAnswer((i) async {
      log.add('download:${i.positionalArguments[0]}');
      return [1, 2, 3];
    });
    when(() => media.saveBytes(any(), any())).thenAnswer(
      (i) async => log.add(
        'saveBytes:${i.positionalArguments[0]}'
        ':${(i.positionalArguments[1] as List).join(',')}',
      ),
    );
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  group('signed out', () {
    test('neither sync nor trigger touches local data', () async {
      when(() => remote.isSignedIn).thenReturn(false);
      pending([pendingFile('a')]);
      dirty(decks: [deck('d1')]);

      await service.sync();
      await service.trigger();

      expect(log, isEmpty);
      verifyNever(() => local.adoptOwner(any()));
    });
  });

  group('offline and failed steps', () {
    test('work saved offline is pushed when the retry succeeds', () async {
      dirty(decks: [deck('d1')]);
      var attempts = 0;
      when(() => remote.pushDecks(any())).thenAnswer((i) async {
        if (++attempts == 1) throw const SocketException('offline');
        log.add('pushDecks:${ids(i.positionalArguments[0])}');
      });
      final s = retrying([Duration.zero]);

      await s.trigger();
      expect(count('markClean'), 0);
      await pumpEventQueue();

      expect(log, containsAllInOrder(['pushDecks:d1', 'markClean:d1|']));
    });

    // Cards must not reach the server before their images.
    test('a failed upload stops the sync before the push', () async {
      pending([pendingFile('a')]);
      dirty(decks: [deck('d1')]);
      when(() => mediaRemote.uploadImage(any(), any()))
          .thenThrow(StateError('x'));

      await expectLater(service.sync(), throwsA(isA<StateError>()));

      expect(log, isEmpty);
    });

    test('a failed push marks nothing clean and skips the pull', () async {
      dirty(decks: [deck('d1')], cards: [card('c1')]);
      when(() => remote.pushCards(any())).thenThrow(StateError('x'));

      await expectLater(service.sync(), throwsA(isA<StateError>()));

      expect(count('markClean'), 0);
      expect(count('pull'), 0);
    });

    test('a failed pull applies nothing but keeps the push', () async {
      dirty(decks: [deck('d1')]);
      when(() => remote.pull(any<String?>())).thenThrow(StateError('x'));
      liveHashes = () => {'img'};

      await expectLater(service.sync(), throwsA(isA<StateError>()));

      expect(log, contains('markClean:d1|'));
      expect(count('applyPull'), 0);
      expect(count('download'), 0);
    });

    test('a failed apply skips the downloads', () async {
      when(
        () => local.applyPull(
          decks: any(named: 'decks'),
          cards: any(named: 'cards'),
          cursor: any<String?>(named: 'cursor'),
        ),
      ).thenThrow(StateError('x'));
      liveHashes = () => {'img'};

      await expectLater(service.sync(), throwsA(isA<StateError>()));

      expect(count('download'), 0);
    });

    test('sync reports the error and still throws', () async {
      final error = StateError('x');
      when(() => remote.pull(any<String?>())).thenThrow(error);

      await expectLater(service.sync(), throwsA(same(error)));

      expect(errors, [error]);
    });

    test('trigger swallows a failed sync', () async {
      when(() => remote.pull(any<String?>())).thenThrow(StateError('x'));

      await service.trigger();

      verify(() => remote.pull(any<String?>())).called(1);
    });
  });

  group('automatic retry', () {
    void alwaysOffline(void Function() onPull) =>
        when(() => remote.pull(any<String?>())).thenAnswer((_) async {
          onPull();
          throw StateError('offline');
        });

    test('reports only the first failure and stops retrying', () async {
      var pulls = 0;
      alwaysOffline(() => pulls++);
      final s = retrying([Duration.zero, Duration.zero]);

      await s.trigger();
      await pumpEventQueue();

      expect(pulls, 3);
      expect(errors, hasLength(1));
    });

    test('a new trigger after the last retry starts a new round', () async {
      var pulls = 0;
      alwaysOffline(() => pulls++);
      final s = retrying([Duration.zero]);
      await s.trigger();
      await pumpEventQueue();

      await s.trigger();
      await pumpEventQueue();

      expect(pulls, 4);
      expect(errors, hasLength(2));
    });

    test('a sync started before the retry fires cancels it', () async {
      var pulls = 0;
      when(() => remote.pull(any<String?>())).thenAnswer((_) async {
        if (++pulls == 1) throw StateError('offline');
        return pulled;
      });
      final s = retrying([const Duration(milliseconds: 50)]);
      await s.trigger();

      await s.sync();
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(pulls, 2);
    });

    test('dispose cancels a pending retry', () async {
      var pulls = 0;
      alwaysOffline(() => pulls++);
      final s = retrying([const Duration(milliseconds: 50)]);
      await s.trigger();

      s.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(pulls, 1);
    });

    // Offline, a retry can still be waiting on the network when the user pulls
    // to refresh. The user asked, so the failure has to be shown.
    test('a refresh that joins a silent retry reports the failure', () async {
      final gate = Completer<void>();
      var pulls = 0;
      when(() => remote.pull(any<String?>())).thenAnswer((_) async {
        if (++pulls == 2) await gate.future;
        throw StateError('offline');
      });
      final s = retrying([Duration.zero]);
      await s.trigger();
      await pumpEventQueue();
      expect(pulls, 2);

      final refresh = s.trigger();
      gate.complete();
      await refresh;

      expect(errors, hasLength(2));
    });
  });

  group('overlapping calls', () {
    test('calls during a run share it and cause exactly one rerun', () async {
      final gate = Completer<void>();
      var pulls = 0;
      when(() => remote.pull(any<String?>())).thenAnswer((_) async {
        if (++pulls == 1) await gate.future;
        return pulled;
      });

      final first = service.sync();
      await pumpEventQueue();
      final second = service.sync();
      final third = service.sync();
      await pumpEventQueue();
      expect(pulls, 1);

      gate.complete();
      await Future.wait([first, second, third]);

      expect(pulls, 2);
    });

    test('a save during a push is pushed by the rerun', () async {
      final gate = Completer<void>();
      var reads = 0;
      when(() => local.dirtyDecks())
          .thenAnswer((_) async => ++reads == 1 ? [deck('d1')] : [deck('d2')]);
      when(() => remote.pushDecks(any())).thenAnswer((i) async {
        log.add('pushDecks:${ids(i.positionalArguments[0])}');
        if (count('pushDecks') == 1) await gate.future;
      });

      final first = service.sync();
      await pumpEventQueue();
      final second = service.sync();
      gate.complete();
      await Future.wait([first, second]);

      expect(
        log.where(
          (e) => e.startsWith('pushDecks') || e.startsWith('markClean'),
        ),
        ['pushDecks:d1', 'markClean:d1|', 'pushDecks:d2', 'markClean:d2|'],
      );
    });

    test('a call after a run finished starts a new one', () async {
      await service.sync();
      await service.sync();

      expect(count('pull'), 2);
    });

    test(
      'a shared failure reaches every caller and is reported once',
      () async {
        final gate = Completer<void>();
        var pulls = 0;
        when(() => remote.pull(any<String?>())).thenAnswer((_) async {
          if (++pulls == 1) {
            await gate.future;
            throw StateError('boom');
          }
          return pulled;
        });

        final first = service.sync();
        await pumpEventQueue();
        final second = service.sync();
        final firstFails = expectLater(first, throwsA(isA<StateError>()));
        final secondFails = expectLater(second, throwsA(isA<StateError>()));
        gate.complete();
        await firstFails;
        await secondFails;
        expect(errors, hasLength(1));

        await service.sync();

        expect(pulls, 2);
      },
    );
  });

  group('a successful run', () {
    test('uploads, pushes, pulls, then downloads, in that order', () async {
      pending([pendingFile('a')]);
      dirty(decks: [deck('d1')], cards: [card('c1')]);
      storedCursor = 'c0';
      pulled = const PullBatch(decks: [], cards: [], cursor: 'c1');
      // The image is referenced only by pulled cards.
      liveHashes = () => log.contains('applyPull:c1') ? {'img'} : {};

      await service.sync();

      expect(log, [
        'upload:a',
        'markUploaded:a',
        'pushDecks:d1',
        'pushCards:c1',
        'markClean:d1|c1',
        'pull:c0',
        'applyPull:c1',
        'download:img',
        'saveBytes:img:1,2,3',
      ]);
      expect(errors, isEmpty);
    });

    test('marks each image uploaded only after its upload', () async {
      pending([pendingFile('a'), pendingFile('b')]);

      await service.sync();

      expect(
        log.where(
          (e) => e.startsWith('upload') || e.startsWith('markUploaded'),
        ),
        ['upload:a', 'markUploaded:a', 'upload:b', 'markUploaded:b'],
      );
    });

    test('a missing image file does not stop the sync', () async {
      pending([
        MediaFile(
          hash: 'gone',
          path: p.join(tmp.path, 'gone'),
          uploaded: false,
        ),
        pendingFile('b'),
      ]);

      await service.sync();

      expect(log, contains('upload:b'));
      expect(log, isNot(contains('upload:gone')));
      expect(log, isNot(contains('markUploaded:gone')));
      expect(count('pull'), 1);
    });

    test('marks exactly the pushed rows clean', () async {
      dirty(decks: [deck('d1'), deck('d2')], cards: [card('c1')]);

      await service.sync();

      expect(
        log.where((e) => e.startsWith('push') || e.startsWith('markClean')),
        ['pushDecks:d1,d2', 'pushCards:c1', 'markClean:d1,d2|c1'],
      );
    });

    test('pushes nothing when nothing is dirty', () async {
      await service.sync();

      expect(count('pushDecks'), 0);
      expect(count('pushCards'), 0);
    });

    test('applies the pulled batch with its new cursor', () async {
      storedCursor = 'c0';
      pulled = PullBatch(
        decks: [deck('d9')],
        cards: [card('c9')],
        cursor: 'c1',
      );

      await service.sync();

      expect(log, containsAllInOrder(['pull:c0', 'applyPull:c1']));
      verify(
        () => local.applyPull(
          decks: pulled.decks,
          cards: pulled.cards,
          cursor: 'c1',
        ),
      ).called(1);
    });

    test('downloads only images that are not stored yet', () async {
      liveHashes = () => {'have', 'need'};
      storedLocally = {'have'};

      await service.sync();

      expect(log.where((e) => e.contains('need') || e.contains('have')), [
        'download:need',
        'saveBytes:need:1,2,3',
      ]);
    });

    test('one failing download does not stop the others', () async {
      liveHashes = () => {'a', 'b', 'c'};
      when(() => mediaRemote.downloadImage('b'))
          .thenThrow(StateError('missing'));

      await service.sync();

      expect(log, contains('saveBytes:a:1,2,3'));
      expect(log, contains('saveBytes:c:1,2,3'));
    });
  });

  group('account changes', () {
    test('adopts the current user before anything else', () async {
      pending([pendingFile('a')]);
      dirty(decks: [deck('d1')]);
      when(() => local.adoptOwner(any())).thenAnswer((i) async {
        log.add('adopt:${i.positionalArguments[0]}');
        return [];
      });

      await service.sync();

      expect(log.first, 'adopt:u1');
    });

    test('deletes the image files of the wiped account', () async {
      final stale = File(p.join(tmp.path, 'old'))..writeAsBytesSync([1]);
      when(() => local.adoptOwner(any())).thenAnswer((_) async => [stale.path]);

      await service.sync();

      expect(stale.existsSync(), isFalse);
    });

    test('a stale file that is already gone does not stop the sync', () async {
      when(() => local.adoptOwner(any()))
          .thenAnswer((_) async => [p.join(tmp.path, 'missing')]);

      await service.sync();

      expect(count('pull'), 1);
    });

    test('a failed adoption pushes nothing and is reported', () async {
      dirty(decks: [deck('d1')]);
      when(() => local.adoptOwner(any())).thenThrow(StateError('x'));

      await expectLater(service.sync(), throwsA(isA<StateError>()));

      expect(log, isEmpty);
      expect(errors, hasLength(1));
    });

    test('signing out during a run stops it without an error', () async {
      var signedIn = true;
      when(() => remote.isSignedIn).thenAnswer((_) => signedIn);
      pending([pendingFile('a')]);
      dirty(decks: [deck('d1')]);
      when(() => mediaRemote.uploadImage(any(), any())).thenAnswer((_) async {
        signedIn = false;
      });

      await expectLater(
        service.sync(),
        throwsA(isA<AccountChangedException>()),
      );

      expect(count('pushDecks'), 0);
      expect(errors, isEmpty);
    });

    test('an account switch before the push stops the run', () async {
      dirty(decks: [deck('d1')]);
      switchAccountAfter(1);

      await expectLater(
        service.sync(),
        throwsA(isA<AccountChangedException>()),
      );

      expect(count('pushDecks'), 0);
      expect(errors, isEmpty);
    });

    test('an account switch during the push prevents the pull', () async {
      dirty(decks: [deck('d1')]);
      switchAccountAfter(2);

      await expectLater(
        service.sync(),
        throwsA(isA<AccountChangedException>()),
      );

      expect(count('pushDecks'), 1);
      expect(count('pull'), 0);
    });

    test('an account change is not retried', () async {
      dirty(decks: [deck('d1')]);
      switchAccountAfter(1);
      final s = retrying([Duration.zero]);

      await s.trigger();
      await pumpEventQueue();

      verify(() => local.adoptOwner(any())).called(1);
    });
  });
}
