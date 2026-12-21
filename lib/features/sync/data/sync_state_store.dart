import 'package:flas_/core/database/database.dart';

class SyncStateStore {
  const SyncStateStore(this.db);

  final AppDatabase db;

  static const _cursorKey = 'cursor';
  static const _ownerKey = 'owner';

  Future<String?> cursor() => _read(_cursorKey);
  Future<void> setCursor(String value) => _write(_cursorKey, value);
  Future<void> clearCursor() => _remove(_cursorKey);

  Future<String?> owner() => _read(_ownerKey);
  Future<void> setOwner(String value) => _write(_ownerKey, value);

  Future<String?> _read(String key) async {
    final row = await (db.select(
      db.syncState,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _write(String key, String value) => db
      .into(db.syncState)
      .insertOnConflictUpdate(
        SyncStateCompanion.insert(key: key, value: value),
      );

  Future<void> _remove(String key) =>
      (db.delete(db.syncState)..where((s) => s.key.equals(key))).go();
}
