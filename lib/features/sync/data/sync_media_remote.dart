import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

class SyncMediaRemote {
  const SyncMediaRemote(this._client);

  final SupabaseClient _client;

  String get userId => _client.auth.currentUser!.id;

  Future<void> uploadImage(String hash, File file) async => await _client
      .storage
      .from('media')
      .upload(
        '$userId/$hash',
        file,
        fileOptions: const FileOptions(upsert: true),
      );

  Future<List<int>> downloadImage(String hash) =>
      _client.storage.from('media').download('$userId/$hash');
}
