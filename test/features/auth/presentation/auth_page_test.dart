import 'dart:async';

import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/auth_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../helpers/pump_app.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockSession extends Mock implements Session {}

const _password = 'Passw0rd!';
const _unreachable = 'Could not reach the server. Check your connection.';

Finder _field(String label) => find.widgetWithText(TextFormField, label);

String _text(WidgetTester tester, String label) =>
    tester.widget<TextFormField>(_field(label)).controller!.text;

Finder get _submit => find.byType(FilledButton);

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _fill(
  WidgetTester tester, {
  String email = 'a@b.co',
  String password = _password,
}) async {
  await tester.enterText(_field('Email'), email);
  await tester.enterText(_field('Password'), password);
  await tester.pump();
}

void main() {
  late _MockAuthService service;
  late StreamController<Session?> sessions;

  setUp(() {
    service = _MockAuthService();
    sessions = StreamController<Session?>.broadcast();
    when(() => service.sessionChanges).thenAnswer((_) => sessions.stream);
    when(() => service.currentSession).thenReturn(null);
    when(() => service.signIn(any(), any())).thenAnswer((_) async {});
    when(() => service.register(any(), any())).thenAnswer((_) async => true);
  });

  tearDown(() {
    sessions.close();
  });

  Future<void> open(WidgetTester tester) async {
    await pumpApp(
      tester,
      const AuthPage(),
      overrides: [authServiceProvider.overrideWithValue(service)],
      asPushedRoute: true,
      surfaceSize: const Size(800, 1600),
    );
    await tester.pumpAndSettle();
  }

  group('sign in', () {
    testWidgets('an empty form sends nothing', (tester) async {
      await open(tester);

      await _press(tester, _submit);

      expect(find.text('Required'), findsOneWidget);
      verifyNever(() => service.signIn(any(), any()));
    });

    testWidgets('sends a trimmed email and the password as typed', (
      tester,
    ) async {
      await open(tester);
      await _fill(tester, email: ' a@b.co ', password: ' Passw0rd! ');

      await _press(tester, _submit);

      verify(() => service.signIn('a@b.co', ' Passw0rd! ')).called(1);
    });

    testWidgets('closes the page once the session arrives', (tester) async {
      when(() => service.signIn(any(), any()))
          .thenAnswer((_) async => sessions.add(_MockSession()));
      await open(tester);
      await _fill(tester);

      await _press(tester, _submit);

      expect(find.byType(AuthPage), findsNothing);
      expect(find.byKey(pumpAppRootKey), findsOneWidget);
    });

    testWidgets('offline shows a readable message and can be retried', (
      tester,
    ) async {
      when(() => service.signIn(any(), any())).thenThrow(
        AuthRetryableFetchException(
          message: 'SocketException: Failed host lookup',
        ),
      );
      await open(tester);
      await _fill(tester);

      await _press(tester, _submit);

      expect(find.text(_unreachable), findsOneWidget);
      expect(find.textContaining('SocketException'), findsNothing);
      expect(_text(tester, 'Email'), 'a@b.co');
      expect(_text(tester, 'Password'), _password);

      await _press(tester, _submit);
      verify(() => service.signIn(any(), any())).called(2);
    });

    testWidgets('rejected credentials show the server message', (tester) async {
      when(() => service.signIn(any(), any())).thenThrow(
        AuthException('Invalid login credentials', code: 'invalid_credentials'),
      );
      await open(tester);
      await _fill(tester);

      await _press(tester, _submit);

      expect(find.text('Invalid login credentials'), findsOneWidget);
    });

    testWidgets('a pending request cannot be sent twice', (tester) async {
      final gate = Completer<void>();
      when(() => service.signIn(any(), any())).thenAnswer((_) => gate.future);
      await open(tester);
      await _fill(tester);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(tester.widget<FilledButton>(_submit).onPressed, isNull);
      await tester.tap(_submit);
      await tester.pump();

      verify(() => service.signIn(any(), any())).called(1);
      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('leaving a hanging request is safe when it fails later', (
      tester,
    ) async {
      final gate = Completer<void>();
      when(() => service.signIn(any(), any())).thenAnswer((_) => gate.future);
      await open(tester);
      await _fill(tester);
      await tester.tap(_submit);
      await tester.pump();

      await _press(tester, find.byTooltip('Back'));
      gate.completeError(AuthRetryableFetchException(message: 'offline'));
      await tester.pumpAndSettle();

      expect(find.byType(AuthPage), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('register', () {
    Future<void> openRegister(WidgetTester tester) async {
      await open(tester);
      await _press(tester, find.text('No account? Register'));
      await _fill(tester);
    }

    testWidgets('mismatched passwords send nothing', (tester) async {
      await openRegister(tester);
      await tester.enterText(_field('Confirm password'), 'Passw0rd?');

      await _press(tester, _submit);

      expect(find.text('Passwords do not match'), findsOneWidget);
      verifyNever(() => service.register(any(), any()));
    });

    testWidgets('sends the email and password', (tester) async {
      await openRegister(tester);
      await tester.enterText(_field('Confirm password'), _password);

      await _press(tester, _submit);

      verify(() => service.register('a@b.co', _password)).called(1);
      verifyNever(() => service.signIn(any(), any()));
    });

    testWidgets('switching modes keeps the input and clears the error', (
      tester,
    ) async {
      when(() => service.signIn(any(), any()))
          .thenThrow(AuthException('Invalid login credentials'));
      await open(tester);
      await _fill(tester);
      await _press(tester, _submit);

      await _press(tester, find.text('No account? Register'));
      expect(find.text('Invalid login credentials'), findsNothing);
      await _press(tester, find.text('Have an account? Sign in'));
      await _press(tester, find.text('No account? Register'));

      expect(_field('Confirm password'), findsOneWidget);
      expect(_text(tester, 'Email'), 'a@b.co');
      expect(_text(tester, 'Password'), _password);
    });
  });
}
