import 'package:flas_/core/database/database.dart';
import 'package:flas_/features/appearance/data/appearance_store.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flas_/features/appearance/presentation/appearance_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_app.dart';

const _tall = Size(800, 1600);

const _custom = AppearanceSettings(
  themeMode: .dark,
  fontId: 'system',
  iconSet: .outlined,
  motion: .off,
);

Future<AppearanceSettings> _saved(WidgetTester tester, AppDatabase db) =>
    tester.runReal(() => AppearanceStore(db).load());

Future<(ThemeMode, String, AppIconSet, MotionSpeed)> _values(
  WidgetTester tester,
  AppDatabase db,
) async {
  final s = await _saved(tester, db);
  return (s.themeMode, s.fontId, s.iconSet, s.motion);
}

Future<void> _open(
  WidgetTester tester,
  AppDatabase db, [
  AppearanceSettings appearance = const AppearanceSettings(),
]) async {
  // Opens the database in real time, before any write starts in fake time.
  await _saved(tester, db);
  await pumpApp(
    tester,
    const AppearancePage(),
    db: db,
    appearance: appearance,
    surfaceSize: _tall,
  );
}

Future<void> _finishSave(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await _finishSave(tester);
}

// "System" is also a font name, so theme segments are searched on their own.
Finder _segment(String label) => find.descendant(
  of: find.byType(SegmentedButton<ThemeMode>),
  matching: find.text(label),
);

Finder _font(String label) => find.widgetWithText(RadioListTile<String>, label);

bool? _cardSelected(WidgetTester tester, String label) => tester
    .widget<Semantics>(
      find
          .ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.button == true,
            ),
          )
          .first,
    )
    .properties
    .selected;

Slider _slider(WidgetTester tester) =>
    tester.widget<Slider>(find.byType(Slider));

void main() {
  testApp('shows the settings currently in use', (tester, db) async {
    await _open(tester, db, _custom);

    final theme = tester.widget<SegmentedButton<ThemeMode>>(
      find.byType(SegmentedButton<ThemeMode>),
    );
    final fonts = tester.widget<RadioGroup<String>>(
      find.byType(RadioGroup<String>),
    );

    expect(theme.selected, {ThemeMode.dark});
    expect(fonts.groupValue, 'system');
    expect(_cardSelected(tester, 'Outlined'), isTrue);
    expect(_cardSelected(tester, 'Rounded'), isFalse);
    expect(_cardSelected(tester, 'Filled'), isFalse);
    expect(_slider(tester).value, 0);
    expect(find.text('Off'), findsOneWidget);
  });

  testApp('each theme segment saves its mode', (tester, db) async {
    await _open(tester, db);

    for (final (label, mode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
      ('System', ThemeMode.system),
    ]) {
      await _tap(tester, _segment(label));

      expect((await _saved(tester, db)).themeMode, mode, reason: label);
    }
  });

  testApp('each icon card saves its set', (tester, db) async {
    await _open(tester, db);

    for (final (label, set) in [
      ('Filled', AppIconSet.filled),
      ('Outlined', AppIconSet.outlined),
      ('Rounded', AppIconSet.rounded),
    ]) {
      await _tap(tester, find.text(label));

      expect((await _saved(tester, db)).iconSet, set, reason: label);
      expect(_cardSelected(tester, label), isTrue, reason: label);
    }
  });

  testApp('each font choice saves its id', (tester, db) async {
    await _open(tester, db);

    await _tap(tester, _font('System'));
    expect((await _saved(tester, db)).fontId, 'system');

    await _tap(tester, _font('Fredoka'));
    expect((await _saved(tester, db)).fontId, 'fredoka');
  });

  testApp('each slider position saves its speed', (tester, db) async {
    await _open(tester, db);

    for (final (position, speed) in [
      (0, MotionSpeed.off),
      (1, MotionSpeed.slow),
      (3, MotionSpeed.fast),
      (2, MotionSpeed.normal),
    ]) {
      _slider(tester).onChanged!(position.toDouble());
      await _finishSave(tester);

      expect((await _saved(tester, db)).motion, speed, reason: speed.label);
      expect(find.text(speed.label), findsOneWidget);
    }
  });

  testApp('the slider can be dragged to both ends', (tester, db) async {
    await _open(tester, db);

    await tester.drag(find.byType(Slider), const Offset(800, 0));
    await _finishSave(tester);
    expect((await _saved(tester, db)).motion, MotionSpeed.fast);

    await tester.drag(find.byType(Slider), const Offset(-800, 0));
    await _finishSave(tester);
    expect((await _saved(tester, db)).motion, MotionSpeed.off);
  });

  testApp('changing one setting keeps the others', (tester, db) async {
    await _open(tester, db, _custom);

    await _tap(tester, _segment('Light'));
    expect(await _values(tester, db), (
      ThemeMode.light,
      'system',
      AppIconSet.outlined,
      MotionSpeed.off,
    ));

    await _tap(tester, find.text('Filled'));
    expect(await _values(tester, db), (
      ThemeMode.light,
      'system',
      AppIconSet.filled,
      MotionSpeed.off,
    ));
  });
}
