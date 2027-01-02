import 'dart:async';

import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/account_page.dart';
import 'package:flas_/features/auth/presentation/change_email_page.dart';
import 'package:flas_/features/auth/presentation/change_password_page.dart';
import 'package:flas_/features/auth/presentation/verify_password_dialog_gate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../helpers/pump_app.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockSession extends Mock implements Session {}

class _MockUser extends Mock implements User {}

const _unreachable = 'Could not reach the server. Check your connection.';

Finder get _confirm => find.widgetWithText(TextButton, 'Confirm');

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  late _MockAuthService service;
  late StreamController<Session?> sessions;

  setUp(() {
    service = _MockAuthService();
    sessions = StreamController<Session?>.broadcast();

    final user = _MockUser();
    when(() => user.email).thenReturn('me@x.com');
    final session = _MockSession();
    when(() => session.user).thenReturn(user);

    when(() => service.sessionChanges).thenAnswer((_) => sessions.stream);
    when(() => service.currentSession).thenReturn(session);
    when(() => service.verifyPassword(any())).thenAnswer((_) async {});
  });

  tearDown(() {
    sessions.close();
  });

  Future<void> open(WidgetTester tester) async {
    await pumpApp(
      tester,
      const AccountPage(),
      overrides: [authServiceProvider.overrideWithValue(service)],
      asPushedRoute: true,
    );
    await tester.pumpAndSettle();
  }

  Future<void> submitPassword(WidgetTester tester) async {
    await tester.enterText(find.byType(TextFormField), 'secret');
    await tester.pump();
    await _press(tester, _confirm);
  }

  testWidgets('shows the stored email offline', (tester) async {
    await open(tester);

    expect(find.text('me@x.com'), findsOneWidget);
  });

  testWidgets('signing out returns to the root', (tester) async {
    when(() => service.signOut()).thenAnswer((_) async => sessions.add(null));
    await open(tester);

    await _press(tester, find.text('Sign out'));

    expect(find.byType(AccountPage), findsNothing);
    expect(find.byKey(pumpAppRootKey), findsOneWidget);
  });

  for (final (tile, page) in [
    ('Email', ChangeEmailPage),
    ('Password', ChangePasswordPage),
  ]) {
    testWidgets('$tile opens only after verification', (tester) async {
      await open(tester);

      await _press(tester, find.text(tile));
      expect(find.byType(page), findsNothing);
      await submitPassword(tester);

      verify(() => service.verifyPassword('secret')).called(1);
      expect(find.byType(page), findsOneWidget);
    });
  }

  testWidgets('cancelling opens nothing', (tester) async {
    await open(tester);
    await _press(tester, find.text('Email'));

    await _press(tester, find.text('Cancel'));

    expect(find.byType(ChangeEmailPage), findsNothing);
    verifyNever(() => service.verifyPassword(any()));
  });

  for (final (reason, error, message) in [
    (
      'offline',
      AuthRetryableFetchException(message: 'SocketException'),
      _unreachable,
    ),
    (
      'a wrong password',
      AuthException('raw', code: 'invalid_credentials'),
      'Current password is incorrect',
    ),
  ]) {
    testWidgets('$reason keeps the dialog and opens nothing', (tester) async {
      when(() => service.verifyPassword(any())).thenThrow(error);
      await open(tester);
      await _press(tester, find.text('Email'));

      await submitPassword(tester);

      expect(find.text(message), findsOneWidget);
      expect(find.byType(VerifyPasswordDialogGate), findsOneWidget);
      expect(find.byType(ChangeEmailPage), findsNothing);
    });
  }

  testWidgets('cancelling a hanging check ignores its late success', (
    tester,
  ) async {
    final gate = Completer<void>();
    when(() => service.verifyPassword(any())).thenAnswer((_) => gate.future);
    await open(tester);
    await _press(tester, find.text('Email'));
    await submitPassword(tester);
    expect(tester.widget<TextButton>(_confirm).onPressed, isNull);

    await _press(tester, find.text('Cancel'));
    gate.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AccountPage), findsOneWidget);
    expect(find.byType(ChangeEmailPage), findsNothing);
  });
}
