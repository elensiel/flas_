import 'dart:async';
import 'dart:io';

import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/media/data/media_store.dart';
import 'package:flas_/features/sync/data/pull_pager.dart';
import 'package:flas_/features/sync/data/sync_local_store.dart';
import 'package:flas_/features/sync/data/sync_media_remote.dart';
import 'package:flas_/features/sync/data/sync_remote.dart';
import 'package:flas_/features/sync/application/sync_service.dart';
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

  // Every collaborator call that matters is appended here, so tests can
  // assert what ran and in which order.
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

  // A pending upload whose file exists on disk.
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

  setUp(() {
    local = MockLocal();
    remote = MockRemote();
    media = MockMedia();
    mediaRemote = MockMediaRemote();
    errors = [];
    service = SyncService(
      local: local,
      remote: remote,
      media: media,
      mediaRemote: mediaRemote,
      onError: errors.add,
      retryDelays: const [],
    );
    tmp = Directory.systemTemp.createTempSync('sync_service_test_');
    log = [];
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
    setUp(() => when(() => remote.isSignedIn).thenReturn(false));

    test('sync does nothing', () async {
      pending([pendingFile('a')]);
      dirty(decks: [deck('d1')]);

      await service.sync();

      expect(log, isEmpty);
    });

    test('trigger does nothing and does not throw', () async {
      await service.trigger();

      expect(log, isEmpty);
    });
  });

  group('a full run', () {
    test('uploads, pushes, pulls, then downloads, in that order', () async {
      pending([pendingFile('a')]);
      dirty(decks: [deck('d1')], cards: [card('c1')]);
      storedCursor = 'c0';
      pulled = const PullBatch(decks: [], cards: [], cursor: 'c1');
      // Only the pulled cards reference this image, so it can be found only
      // after applyPull.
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
    });
  });

  group('upload', () {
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

    test(
      'a missing file is skipped, stays pending and does not stop the sync',
      () async {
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
      },
    );

    // Decision: pushing a card before its image is on the server would let
    // other devices fetch a card whose image does not exist yet.
    test(
      'a failed upload stays pending and stops the sync before the push',
      () async {
        pending([pendingFile('a')]);
        dirty(decks: [deck('d1')]);
        when(() => mediaRemote.uploadImage(any(), any()))
            .thenThrow(StateError('x'));

        await expectLater(service.sync(), throwsA(isA<StateError>()));

        expect(log, isEmpty);
      },
    );
  });

  group('push', () {
    test(
      'pushes dirty decks and cards, then marks exactly those clean',
      () async {
        dirty(decks: [deck('d1'), deck('d2')], cards: [card('c1')]);

        await service.sync();

        expect(
          log.where((e) => e.startsWith('push') || e.startsWith('markClean')),
          ['pushDecks:d1,d2', 'pushCards:c1', 'markClean:d1,d2|c1'],
        );
      },
    );

    test('pushes nothing when nothing is dirty', () async {
      await service.sync();

      expect(count('pushDecks'), 0);
      expect(count('pushCards'), 0);
    });

    test('pushes only the kind that is dirty', () async {
      dirty(cards: [card('c1')]);

      await service.sync();

      expect(count('pushDecks'), 0);
      expect(log, contains('pushCards:c1'));
    });

    test('a failed push marks nothing clean and skips the pull', () async {
      dirty(decks: [deck('d1')], cards: [card('c1')]);
      when(() => remote.pushCards(any())).thenThrow(StateError('x'));

      await expectLater(service.sync(), throwsA(isA<StateError>()));

      expect(count('markClean'), 0);
      expect(count('pull'), 0);
    });
  });

  group('pull', () {
    test(
      'sends the stored cursor and applies the batch with its new cursor',
      () async {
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
      },
    );

    test('the first sync pulls without a cursor', () async {
      await service.sync();

      expect(log, contains('pull:null'));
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
  });

  group('download', () {
    test(
      'fetches only images that are not stored yet and saves their bytes',
      () async {
        liveHashes = () => {'have', 'need'};
        storedLocally = {'have'};

        await service.sync();

        expect(log.where((e) => e.contains('need') || e.contains('have')), [
          'download:need',
          'saveBytes:need:1,2,3',
        ]);
      },
    );

    // Decision: one image missing from storage should not keep every image
    // after it from ever downloading. Fails on the current code, where the
    // first error ends the loop and the same hash fails again on each sync.
    test('one failing download does not stop the others', () async {
      liveHashes = () => {'a', 'b', 'c'};
      when(() => mediaRemote.downloadImage('b'))
          .thenThrow(StateError('missing'));

      try {
        await service.sync();
      } catch (_) {
        // Whether sync reports the failure is not part of this test.
      }

      expect(log, contains('saveBytes:a:1,2,3'));
      expect(log, contains('saveBytes:c:1,2,3'));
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

    // A save during a sync calls trigger(). The rerun has to push that edit.
    test(
      'the rerun pushes rows that became dirty during the first push',
      () async {
        final gate = Completer<void>();
        var reads = 0;
        when(
          () => local.dirtyDecks(),
        ).thenAnswer((_) async => ++reads == 1 ? [deck('d1')] : [deck('d2')]);
        when(() => remote.pushDecks(any())).thenAnswer((i) async {
          log.add('pushDecks:${ids(i.positionalArguments[0])}');
          if (log.where((e) => e.startsWith('pushDecks')).length == 1) {
            await gate.future;
          }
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
      },
    );

    test(
      'a call after the run finished starts a new run without a rerun',
      () async {
        await service.sync();
        expect(count('pull'), 1);

        await service.sync();

        expect(count('pull'), 2);
      },
    );

    test(
      'a failed run reaches every caller and does not block later syncs',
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
        expect(pulls, 1);

        await service.sync();

        expect(pulls, 2);
      },
    );
  });

  group('trigger', () {
    test('swallows a failed sync', () async {
      when(() => remote.pull(any<String?>())).thenThrow(StateError('x'));

      await service.trigger();

      verify(() => remote.pull(any<String?>())).called(1);
    });
  });

  group('account switch', () {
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

    test('deletes the image files of the account that was wiped', () async {
      final stale = File(p.join(tmp.path, 'old'))..writeAsBytesSync([1]);
      when(() => local.adoptOwner(any())).thenAnswer((_) async => [stale.path]);

      await service.sync();

      expect(stale.existsSync(), isFalse);
      expect(count('pull'), 1);
    });

    test('a stale file that is already gone does not stop the sync', () async {
      when(() => local.adoptOwner(any()))
          .thenAnswer((_) async => [p.join(tmp.path, 'missing')]);

      await service.sync();

      expect(count('pull'), 1);
    });

    test(
      'a failed adoption stops the sync before anything is pushed',
      () async {
        dirty(decks: [deck('d1')]);
        when(() => local.adoptOwner(any())).thenThrow(StateError('x'));

        await expectLater(service.sync(), throwsA(isA<StateError>()));

        expect(log, isEmpty);
      },
    );

    test(
      'stops before pushing if the account changed during the run',
      () async {
        dirty(decks: [deck('d1')]);
        var reads = 0;
        when(() => remote.userId).thenAnswer((_) => ++reads == 1 ? 'u1' : 'u2');

        await expectLater(
          service.sync(),
          throwsA(isA<AccountChangedException>()),
        );

        expect(count('pushDecks'), 0);
      },
    );
  });

  group('error reporting', () {
    test('a failed sync reports the error and still throws', () async {
      final error = StateError('x');
      when(() => remote.pull(any<String?>())).thenThrow(error);

      await expectLater(service.sync(), throwsA(same(error)));

      expect(errors, [error]);
    });

    test('a successful sync reports nothing', () async {
      await service.sync();

      expect(errors, isEmpty);
    });

    test('a run shared by several callers reports its failure once', () async {
      final gate = Completer<void>();
      when(() => remote.pull(any<String?>())).thenAnswer((_) async {
        await gate.future;
        throw StateError('boom');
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
    });

    test('a failed adoption is reported', () async {
      when(() => local.adoptOwner(any())).thenThrow(StateError('x'));

      await expectLater(service.sync(), throwsA(isA<StateError>()));

      expect(errors, hasLength(1));
    });

    test('an account change during the run is not reported', () async {
      dirty(decks: [deck('d1')]);
      var reads = 0;
      when(() => remote.userId).thenAnswer((_) => ++reads == 1 ? 'u1' : 'u2');

      await expectLater(
        service.sync(),
        throwsA(isA<AccountChangedException>()),
      );

      expect(errors, isEmpty);
    });
  });

  group('automatic retry', () {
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

    int failPulls({int succeedOn = 0}) {
      var pulls = 0;
      when(() => remote.pull(any<String?>())).thenAnswer((_) async {
        if (++pulls != succeedOn) throw StateError('offline');
        return pulled;
      });
      return pulls;
    }

    test('a failed run retries by itself and then succeeds', () async {
      var pulls = 0;
      when(() => remote.pull(any<String?>())).thenAnswer((_) async {
        if (++pulls == 1) throw StateError('offline');
        return pulled;
      });
      final s = retrying([Duration.zero]);

      await s.trigger();
      await pumpEventQueue();

      expect(pulls, 2);
    });

    test('only the first failure is reported', () async {
      var pulls = 0;
      when(() => remote.pull(any<String?>())).thenAnswer((_) async {
        pulls++;
        throw StateError('offline');
      });
      final s = retrying([Duration.zero, Duration.zero]);

      await s.trigger();
      await pumpEventQueue();

      expect(pulls, 3);
      expect(errors, hasLength(1));
    });

    test('stops once the delays run out', () async {
      var pulls = 0;
      when(() => remote.pull(any<String?>())).thenAnswer((_) async {
        pulls++;
        throw StateError('offline');
      });
      final s = retrying([Duration.zero]);

      await s.trigger();
      await pumpEventQueue();
      await pumpEventQueue();

      expect(pulls, 2);
    });

    test(
      'a new trigger after the retries ran out starts a new round',
      () async {
        var pulls = 0;
        when(() => remote.pull(any<String?>())).thenAnswer((_) async {
          pulls++;
          throw StateError('offline');
        });
        final s = retrying([Duration.zero]);
        await s.trigger();
        await pumpEventQueue();
        expect(pulls, 2);

        await s.trigger();
        await pumpEventQueue();

        expect(pulls, 4);
        expect(errors, hasLength(2));
      },
    );

    test('an account change during the run is not retried', () async {
      dirty(decks: [deck('d1')]);
      var reads = 0;
      when(() => remote.userId).thenAnswer((_) => ++reads == 1 ? 'u1' : 'u2');
      var adoptions = 0;
      when(() => local.adoptOwner(any())).thenAnswer((_) async {
        adoptions++;
        return [];
      });
      final s = retrying([Duration.zero]);

      await s.trigger();
      await pumpEventQueue();

      expect(adoptions, 1);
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
      when(() => remote.pull(any<String?>())).thenAnswer((_) async {
        pulls++;
        throw StateError('offline');
      });
      final s = retrying([const Duration(milliseconds: 50)]);
      await s.trigger();

      s.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(pulls, 1);
    });
  });
}
