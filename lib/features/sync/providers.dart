import 'package:flas_/core/database/provider.dart';
import 'package:flas_/features/media/provider.dart';
import 'package:flas_/features/sync/sync_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final syncServiceProvider = Provider(
  (ref) => SyncService(
    db: ref.watch(dbProvider),
    client: Supabase.instance.client,
    media: ref.watch(mediaStoreProvider),
  ),
);
