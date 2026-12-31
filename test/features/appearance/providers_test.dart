import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flas_/core/database/database.dart';
import 'package:flas_/core/database/provider.dart';
import 'package:flas_/features/appearance/data/appearance_store.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flas_/features/appearance/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  ProviderContainer makeContainer([
    AppearanceSettings initial = const AppearanceSettings(),
  ]) {
    final container = ProviderContainer(
      overrides: [
        dbProvider.overrideWithValue(db),
        initialAppearanceProvider.overrideWithValue(initial),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('starts with the settings loaded before launch', () {
    const initial = AppearanceSettings(themeMode: .dark, motion: .off);

    expect(makeContainer(initial).read(appearanceProvider), same(initial));
  });

  test('a change is applied at once and saved', () async {
    final container = makeContainer();
    final seen = <ThemeMode>[];
    container.listen(appearanceProvider, (_, s) => seen.add(s.themeMode));

    container
        .read(appearanceProvider.notifier)
        .update((s) => s.copyWith(themeMode: .dark));

    expect(container.read(appearanceProvider).themeMode, ThemeMode.dark);
    await pumpEventQueue();
    expect(seen, [ThemeMode.dark]);
    expect((await store.load()).themeMode, ThemeMode.dark);
  });

  test('changes to different fields add up', () async {
    final container = makeContainer();

    container.read(appearanceProvider.notifier)
      ..update((s) => s.copyWith(themeMode: .light))
      ..update((s) => s.copyWith(fontId: 'system'))
      ..update((s) => s.copyWith(iconSet: .filled));
    await pumpEventQueue();

    final saved = await store.load();
    expect(saved.themeMode, ThemeMode.light);
    expect(saved.fontId, 'system');
    expect(saved.iconSet, AppIconSet.filled);
    expect(saved.motion, MotionSpeed.normal);
  });

  // Dragging the speed slider fires several updates before any write finishes.
  test('rapid changes leave the last one saved', () async {
    final container = makeContainer();
    final notifier = container.read(appearanceProvider.notifier);

    for (final speed in [
      MotionSpeed.off,
      MotionSpeed.slow,
      MotionSpeed.normal,
      MotionSpeed.fast,
    ]) {
      notifier.update((s) => s.copyWith(motion: speed));
    }
    await pumpEventQueue();

    expect((await store.load()).motion, MotionSpeed.fast);
    expect(await db.select(db.appearances).get(), hasLength(1));
  });

  test('a failed write keeps the new setting and later writes work', () async {
    // Stands in for a full disk.
    await db.customStatement(
      "CREATE TRIGGER fail_save BEFORE INSERT ON appearances "
      "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
    );
    final container = makeContainer();
    final notifier = container.read(appearanceProvider.notifier);

    notifier.update((s) => s.copyWith(themeMode: .dark));
    await pumpEventQueue();

    expect(container.read(appearanceProvider).themeMode, ThemeMode.dark);

    await db.customStatement('DROP TRIGGER fail_save');
    notifier.update((s) => s.copyWith(motion: .off));
    await pumpEventQueue();

    final saved = await store.load();
    expect(saved.themeMode, ThemeMode.dark);
    expect(saved.motion, MotionSpeed.off);
  });
}
