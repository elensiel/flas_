import 'package:flas_/core/theme/icons.dart';
import 'package:flas_/features/auth/presentation/password_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_app.dart';

void main() {
  group('validateNewPassword', () {
    const message = 'Password does not meet the requirements';

    test('accepts a password that meets every rule', () {
      expect(validateNewPassword('Passw0rd!'), isNull);
    });

    test('accepts exactly 8 characters and rejects 7', () {
      expect(validateNewPassword('Aa1!aaaa'), isNull);
      expect(validateNewPassword('Aa1!aaa'), message);
    });

    test('rejects a password missing exactly one rule', () {
      final cases = {
        'no lowercase letter': 'PASSW0RD!',
        'no uppercase letter': 'passw0rd!',
        'no digit': 'Password!',
        'no special character': 'Passw0rdd',
        'empty': '',
      };

      cases.forEach((reason, password) {
        expect(validateNewPassword(password), message, reason: reason);
      });
    });

    test('accepts common special characters', () {
      for (final c in [
        '!',
        '@',
        '#',
        '\$',
        '%',
        '^',
        '&',
        '*',
        '_',
        '-',
        '.',
      ]) {
        expect(validateNewPassword('Passw0rd$c'), isNull, reason: c);
      }
    });
  });

  group('PasswordRuleTiles', () {
    final check = AppIcons.rounded.checkCircle;
    final cancel = AppIcons.rounded.cancel;

    Future<TextEditingController> pumpTiles(WidgetTester tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpApp(
        tester,
        Scaffold(body: PasswordRuleTiles(passwordController: controller)),
      );
      return controller;
    }

    Finder tileIcon(String label, IconData icon) => find.descendant(
      of: find.widgetWithText(Row, label),
      matching: find.byIcon(icon),
    );

    testWidgets('shows every rule unmet and uncoloured before typing', (
      tester,
    ) async {
      await pumpTiles(tester);

      expect(find.byIcon(cancel), findsNWidgets(5));
      expect(find.byIcon(check), findsNothing);
      final icons = tester.widgetList<Icon>(find.byIcon(cancel));
      expect(icons.every((i) => i.color == null), isTrue);
    });

    testWidgets('ticks rules while the password is typed', (tester) async {
      final controller = await pumpTiles(tester);

      controller.text = 'abc';
      await tester.pump();
      expect(find.byIcon(check), findsNWidgets(1));
      expect(find.byIcon(cancel), findsNWidgets(4));

      controller.text = 'Passw0rd!';
      await tester.pump();
      expect(find.byIcon(check), findsNWidgets(5));
      expect(find.byIcon(cancel), findsNothing);
    });

    testWidgets('each tile reflects its own rule', (tester) async {
      final controller = await pumpTiles(tester);

      controller.text = 'Passw0rd';
      await tester.pump();

      for (final label in [
        'At least 8 characters',
        'At least 1 lowercase letter',
        'At least 1 uppercase letter',
        'At least 1 digit',
      ]) {
        expect(tileIcon(label, check), findsOneWidget, reason: label);
      }
      expect(tileIcon('At least 1 special character', cancel), findsOneWidget);
    });

    testWidgets('colors met rules green and unmet rules with the error color', (
      tester,
    ) async {
      final controller = await pumpTiles(tester);
      final error = Theme.of(tester.element(find.byType(PasswordRuleTiles)))
          .colorScheme
          .error;

      controller.text = 'Passw0rd';
      await tester.pump();

      expect(
        tester.widget<Icon>(tileIcon('At least 8 characters', check)).color,
        Colors.green,
      );
      expect(
        tester
            .widget<Icon>(tileIcon('At least 1 special character', cancel))
            .color,
        error,
      );
    });

    testWidgets('clearing the field resets every tile', (tester) async {
      final controller = await pumpTiles(tester);
      controller.text = 'Passw0rd!';
      await tester.pump();

      controller.clear();
      await tester.pump();

      expect(find.byIcon(cancel), findsNWidgets(5));
      final icons = tester.widgetList<Icon>(find.byIcon(cancel));
      expect(icons.every((i) => i.color == null), isTrue);
    });
  });
}
