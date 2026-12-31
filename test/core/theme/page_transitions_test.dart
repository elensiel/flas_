import 'package:flas_/core/theme/page_transitions.dart';
import 'package:flas_/features/appearance/domain/appearance_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  test('scales both directions of the wrapped transition', () {
    const base = FadeUpwardsPageTransitionsBuilder();
    const slow = ScaledPageTransitionsBuilder(base, 1.5);

    expect(slow.transitionDuration, base.transitionDuration * 1.5);
    expect(
      slow.reverseTransitionDuration,
      base.reverseTransitionDuration * 1.5,
    );
  });

  testWidgets('pages open and close with animations off', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) =>
                    Scaffold(appBar: AppBar(), body: const Text('Next')),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
      appearance: const AppearanceSettings(motion: .off),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final route = ModalRoute.of(tester.element(find.text('Next')))!;
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Next'), findsNothing);
  });
}
