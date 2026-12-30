import 'dart:async';
import 'dart:io';

import 'package:flas_/features/media/data/media_store.dart';
import 'package:flas_/features/sync/data/sync_local_store.dart';
import 'package:flas_/features/sync/data/sync_media_remote.dart';
import 'package:flas_/features/sync/data/sync_remote.dart';
import 'package:flas_/features/sync/domain/sync_exceptions.dart';
import 'package:logging/logging.dart';

final _logger = Logger('SyncService');

class SyncService {
  SyncService({
    required this.local,
    required this.remote,
    required this.media,
    required this.mediaRemote,
    this.onError,
    this.retryDelays = _defaultRetryDelays,
  });

  static const _defaultRetryDelays = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 60),
    Duration(minutes: 5),
  ];

  final SyncLocalStore local;
  final SyncRemote remote;
  final MediaStore media;
  final SyncMediaRemote mediaRemote;
  final void Function(Object error)? onError;
  final List<Duration> retryDelays;

  Future<void>? _current;
  bool _queued = false;

  Timer? _retryTimer;
  int _failures = 0;
  bool _silent = false;

  Future<void> sync() {
    _silent = false;
    _failures = 0;
    return _start();
  }

  Future<void> trigger() async {
    try {
      await sync();
    } catch (e, st) {
      _logger.warning('Background sync failed.', e, st);
    }
  }

  void dispose() => _retryTimer?.cancel();

  Future<void> _start() {
    _retryTimer?.cancel();
    if (!remote.isSignedIn) return Future.value();

    final running = _current;
    if (running != null) {
      _queued = true;
      return running;
    }

    final run = _drain().whenComplete(() => _current = null);
    _current = run;
    return run;
  }

  Future<void> _drain() async {
    try {
      do {
        _queued = false;
        final userId = remote.userId;
        await _adoptUser(userId);
        await _uploadMedia();
        _ensureSameUser(userId);
        await _push();
        _ensureSameUser(userId);
        await _pull();
        await _downloadMedia();
      } while (_queued);
    } catch (e) {
      if (e is! AccountChangedException) {
        if (!_silent) onError?.call(e);
        _scheduleRetry();
      }
      rethrow;
    }
  }

  // The token is read per request, so a sign-in during a long run would send
  // this run's rows with the new account's token.
  void _ensureSameUser(String userId) {
    if (!remote.isSignedIn || remote.userId != userId) {
      throw const AccountChangedException();
    }
  }

  // Local rows belong to one account. When another account signs in, the
  // previous account's rows and images are removed so they can never be
  // pushed into the new account.
  Future<void> _adoptUser(String userId) async {
    for (final path in await local.adoptOwner(userId)) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (e, st) {
        _logger.warning('Could not delete $path.', e, st);
      }
    }
  }

  Future<void> _uploadMedia() async {
    for (final m in await media.pendingUploads()) {
      final file = File(m.path);
      if (!await file.exists()) continue;

      await mediaRemote.uploadImage(m.hash, file);
      await media.markUploaded(m.hash);
    }
  }

  Future<void> _push() async {
    final decks = await local.dirtyDecks();
    final cards = await local.dirtyCards();

    if (decks.isNotEmpty) await remote.pushDecks(decks);
    if (cards.isNotEmpty) await remote.pushCards(cards);
    await local.markClean(decks: decks, cards: cards);
  }

  Future<void> _pull() async {
    final batch = await remote.pull(await local.readCursor());
    await local.applyPull(
      decks: batch.decks,
      cards: batch.cards,
      cursor: batch.cursor,
    );
  }

  Future<void> _downloadMedia() async {
    for (final hash in await local.liveImageHashes()) {
      if (await media.file(hash) != null) continue;

      try {
        await media.saveBytes(hash, await mediaRemote.downloadImage(hash));
      } catch (e, st) {
        _logger.warning('Image $hash failed to download.', e, st);
      }
    }
  }

  void _scheduleRetry() {
    if (_failures >= retryDelays.length) return;
    _retryTimer = Timer(retryDelays[_failures++], _retry);
  }

  void _retry() {
    _silent = true;
    _start().catchError((Object e, StackTrace st) {
      _logger.warning('Retry failed.', e, st);
    });
  }
}
