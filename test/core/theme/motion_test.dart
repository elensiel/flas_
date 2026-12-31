import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/core/widgets/app_popup_menu_button.dart';
import 'package:flas_/core/widgets/show_app_modal_bottom_sheet.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

const _off = AppearanceSettings(motion: .off);

Future<Duration> _normalDuration(
  WidgetTester tester,
  AppearanceSettings appearance,
) async {
  late Duration duration;
  await pumpApp(
    tester,
    Builder(
      builder: (context) {
        duration = context.motion.normal;
        return const SizedBox();
      },
    ),
    appearance: appearance,
  );
  return duration;
}

void main() {
  group('context.motion', () {
    for (final (speed, ms) in [
      (MotionSpeed.off, 0),
      (MotionSpeed.slow, 450),
      (MotionSpeed.normal, 300),
      (MotionSpeed.fast, 150),
    ]) {
      testWidgets('${speed.label} gives $ms ms', (tester) async {
        final duration = await _normalDuration(
          tester,
          AppearanceSettings(motion: speed),
        );

        expect(duration, Duration(milliseconds: ms));
      });
    }

    testWidgets('the system reduce motion setting wins', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      final duration = await _normalDuration(
        tester,
        const AppearanceSettings(motion: .slow),
      );

      expect(duration, Duration.zero);
    });
  });

  group('with animations off', () {
    testWidgets('a popup menu opens and selects', (tester) async {
      String? picked;
      await pumpApp(
        tester,
        Scaffold(
          body: AppPopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'a', child: Text('Item')),
            ],
            onSelected: (value) => picked = value,
          ),
        ),
        appearance: _off,
      );

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Item'));
      await tester.pumpAndSettle();

      expect(picked, 'a');
    });

    testWidgets('a bottom sheet opens and closes', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppModalBottomSheet<void>(
                context: context,
                builder: (sheetContext) => TextButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Close'),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
        appearance: _off,
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(find.text('Close'), findsNothing);
    });
  });
}
