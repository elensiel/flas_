import 'dart:async';

import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/change_password_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../helpers/pump_app.dart';

class _MockAuthService extends Mock implements AuthService {}

const _password = 'Passw0rd!';
const _unreachable = 'Could not reach the server. Check your connection.';

Finder get _submit => find.byType(FilledButton);

Finder _field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  late _MockAuthService service;

  setUp(() {
    service = _MockAuthService();
    when(() => service.changePassword(any())).thenAnswer((_) async {});
  });

  Future<void> open(
    WidgetTester tester, {
    String password = _password,
    String? confirm,
  }) async {
    await pumpApp(
      tester,
      const ChangePasswordPage(),
      overrides: [authServiceProvider.overrideWithValue(service)],
      asPushedRoute: true,
      surfaceSize: const Size(800, 1600),
    );
    await tester.pumpAndSettle();
    await tester.enterText(_field('New password'), password);
    await tester.enterText(_field('Confirm password'), confirm ?? password);
    await tester.pump();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(_submit);
    await tester.pumpAndSettle();
  }

  testWidgets('a weak password sends nothing', (tester) async {
    await open(tester, password: 'weak');

    await submit(tester);

    expect(
      find.text('Password does not meet the requirements'),
      findsOneWidget,
    );
    verifyNever(() => service.changePassword(any()));
  });

  testWidgets('a mismatch sends nothing', (tester) async {
    await open(tester, confirm: 'Passw0rd?');

    await submit(tester);

    expect(find.text('Passwords do not match'), findsOneWidget);
    verifyNever(() => service.changePassword(any()));
  });

  testWidgets('success closes the page', (tester) async {
    await open(tester);

    await submit(tester);

    verify(() => service.changePassword(_password)).called(1);
    expect(find.byType(ChangePasswordPage), findsNothing);
    expect(find.text('Password updated.'), findsOneWidget);
  });

  for (final (reason, error, message) in [
    (
      'offline',
      AuthRetryableFetchException(message: 'SocketException'),
      _unreachable,
    ),
    (
      'a reused password',
      AuthException('raw', code: 'same_password'),
      'New password must be different',
    ),
  ]) {
    testWidgets('$reason shows a message and allows a retry', (tester) async {
      when(() => service.changePassword(any())).thenThrow(error);
      await open(tester);

      await submit(tester);

      expect(find.text(message), findsOneWidget);
      await submit(tester);
      verify(() => service.changePassword(_password)).called(2);
    });
  }

  testWidgets('a hanging request blocks resending and is safe to leave', (
    tester,
  ) async {
    final gate = Completer<void>();
    when(() => service.changePassword(any())).thenAnswer((_) => gate.future);
    await open(tester);

    await tester.tap(_submit);
    await tester.pump();
    expect(tester.widget<FilledButton>(_submit).onPressed, isNull);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    gate.completeError(AuthRetryableFetchException(message: 'offline'));
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordPage), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
