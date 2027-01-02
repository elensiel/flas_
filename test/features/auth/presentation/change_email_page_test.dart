import 'dart:async';

import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/change_email_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../helpers/pump_app.dart';

class _MockAuthService extends Mock implements AuthService {}

const _unreachable = 'Could not reach the server. Check your connection.';

Finder get _submit => find.byType(FilledButton);

void main() {
  late _MockAuthService service;

  setUp(() => service = _MockAuthService());

  Future<void> open(WidgetTester tester, [String email = 'new@x.com']) async {
    await pumpApp(
      tester,
      const ChangeEmailPage(),
      overrides: [authServiceProvider.overrideWithValue(service)],
      asPushedRoute: true,
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), email);
    await tester.pump();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(_submit);
    await tester.pumpAndSettle();
  }

  testWidgets('a malformed address sends nothing', (tester) async {
    await open(tester, 'nope');

    await submit(tester);

    expect(find.text('Invalid email'), findsOneWidget);
    verifyNever(() => service.changeEmail(any()));
  });

  for (final (pending, message) in [
    (true, 'Check your inbox to confirm the new email'),
    (false, 'Email updated'),
  ]) {
    testWidgets('pending $pending closes with "$message"', (tester) async {
      when(() => service.changeEmail(any())).thenAnswer((_) async => pending);
      await open(tester);

      await submit(tester);

      expect(find.byType(ChangeEmailPage), findsNothing);
      expect(find.text(message), findsOneWidget);
    });
  }

  testWidgets('offline keeps the input and can be retried', (tester) async {
    when(() => service.changeEmail(any()))
        .thenThrow(AuthRetryableFetchException(message: 'SocketException'));
    await open(tester);

    await submit(tester);

    expect(find.text(_unreachable), findsOneWidget);
    expect(find.text('new@x.com'), findsOneWidget);
    await submit(tester);
    verify(() => service.changeEmail('new@x.com')).called(2);
  });

  testWidgets('a hanging request blocks resending and is safe to leave', (
    tester,
  ) async {
    final gate = Completer<bool>();
    when(() => service.changeEmail(any())).thenAnswer((_) => gate.future);
    await open(tester);

    await tester.tap(_submit);
    await tester.pump();
    expect(tester.widget<FilledButton>(_submit).onPressed, isNull);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    gate.completeError(AuthRetryableFetchException(message: 'offline'));
    await tester.pumpAndSettle();

    expect(find.byType(ChangeEmailPage), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
