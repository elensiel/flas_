import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/theme/typography.dart';
import 'package:flas_/features/appearance/data/appearance_store.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flas_/features/sync/data/sync_local_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

void main() {
  late AppDatabase db;
  late AppearanceStore store;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = AppearanceStore(db);
  });

  tearDown(() => db.close());

  // No value here is a default, so a field that is not restored shows up.
  const custom = AppearanceSettings(
    themeMode: .dark,
    fontId: 'system',
    iconSet: .outlined,
    motion: .off,
  );

  void expectSettings(
    AppearanceSettings s, {
    ThemeMode themeMode = .dark,
    String fontId = 'system',
    AppIconSet iconSet = .outlined,
    MotionSpeed motion = .off,
  }) {
    expect(s.themeMode, themeMode);
    expect(s.fontId, fontId);
    expect(s.iconSet, iconSet);
    expect(s.motion, motion);
  }

  Future<void> putRow({
    String themeMode = 'dark',
    String fontId = 'system',
    String iconSet = 'outlined',
    String motion = 'off',
  }) => db
      .into(db.appearances)
      .insert(
        AppearancesCompanion.insert(
          id: 'local',
          themeMode: themeMode,
          fontId: fontId,
          iconSet: iconSet,
          motion: motion,
        ),
      );

  test('a first launch gets the defaults', () async {
    final s = await store.load();

    expectSettings(
      s,
      themeMode: .system,
      fontId: 'fredoka',
      iconSet: .rounded,
      motion: .normal,
    );
    expect(AppFonts.byId(s.fontId).id, s.fontId);
  });

  test('loads every saved field', () async {
    await store.save(custom);

    final s = await store.load();

    expectSettings(s);
    expect(AppFonts.byId(s.fontId).family, isNull);
  });

  test('saving again replaces the previous settings', () async {
    await store.save(const AppearanceSettings());
    await store.save(custom);

    expectSettings(await store.load());
    expect(await db.select(db.appearances).get(), hasLength(1));
  });

  // load() runs before runApp, so a value this build does not know must not
  // throw.
  group('unknown stored values', () {
    test('theme mode falls back and keeps the rest', () async {
      await putRow(themeMode: 'sepia');

      expectSettings(await store.load(), themeMode: .system);
    });

    test('icon set falls back and keeps the rest', () async {
      await putRow(iconSet: 'sharp');

      expectSettings(await store.load(), iconSet: .rounded);
    });

    test('motion falls back and keeps the rest', () async {
      await putRow(motion: 'instant');

      expectSettings(await store.load(), motion: .normal);
    });

    test('font id still resolves to a bundled font', () async {
      await putRow(fontId: 'removed-font');

      final s = await store.load();

      expect(AppFonts.byId(s.fontId).family, 'Fredoka');
    });
  });

  // Appearance belongs to the device, not the account.
  test('settings survive an account switch', () async {
    final syncStore = SyncLocalStore(db);
    await syncStore.adoptOwner('u1');
    await store.save(custom);

    await syncStore.adoptOwner('u2');

    expectSettings(await store.load());
  });
}
