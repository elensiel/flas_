import 'dart:io';

import 'package:flas_/features/media/data/media_store.dart';
import 'package:flas_/features/sync/data/sync_local_store.dart';
import 'package:flas_/features/sync/data/sync_media_remote.dart';
import 'package:flas_/features/sync/data/sync_remote.dart';
import 'package:logging/logging.dart';

final _logger = Logger('SyncService');

class SyncService {
  SyncService({
    required this.local,
    required this.remote,
    required this.media,
    required this.mediaRemote,
  });

  final SyncLocalStore local;
  final SyncRemote remote;
  final MediaStore media;
  final SyncMediaRemote mediaRemote;

  Future<void>? _current;
  bool _queued = false;

  Future<void> sync() {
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

  Future<void> trigger() async {
    try {
      await sync();
    } catch (e, st) {
      _logger.warning('Background sync failed.', e, st);
    }
  }

  Future<void> _drain() async {
    do {
      _queued = false;
      await _uploadMedia();
      await _push();
      await _pull();
      await _downloadMedia();
    } while (_queued);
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
}
