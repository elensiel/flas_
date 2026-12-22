import 'package:flas_/core/database/provider.dart';
import 'package:flas_/features/media/provider.dart';
import 'package:flas_/features/sync/application/sync_failure_notifier.dart';
import 'package:flas_/features/sync/data/sync_local_store.dart';
import 'package:flas_/features/sync/data/sync_media_remote.dart';
import 'package:flas_/features/sync/data/sync_remote.dart';
import 'package:flas_/features/sync/application/sync_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final syncFailureProvider = NotifierProvider<SyncFailureNotifier, SyncFailure?>(
  SyncFailureNotifier.new,
);

final syncServiceProvider = Provider((ref) {
  final service = SyncService(
    local: SyncLocalStore(ref.watch(dbProvider)),
    remote: SyncRemote(Supabase.instance.client),
    media: ref.watch(mediaStoreProvider),
    mediaRemote: SyncMediaRemote(Supabase.instance.client),
    onError: (error) => ref.read(syncFailureProvider.notifier).report(error),
  );
  ref.onDispose(service.dispose);
  return service;
});
