import 'dart:async';

import 'package:flas_/features/appearance/presentation/appearance_page.dart';
import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/account_page.dart';
import 'package:flas_/features/auth/presentation/auth_page.dart';
import 'package:flas_/features/settings/presentation/menu_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../helpers/pump_app.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockSession extends Mock implements Session {}

class _MockUser extends Mock implements User {}

const _hint = 'Sync your decks across devices';

void main() {
  late _MockAuthService service;
  late StreamController<Session?> sessions;

  Session signedIn() {
    final user = _MockUser();
    when(() => user.email).thenReturn('me@x.com');
    final session = _MockSession();
    when(() => session.user).thenReturn(user);
    return session;
  }

  setUp(() {
    service = _MockAuthService();
    sessions = StreamController<Session?>.broadcast();
    when(() => service.sessionChanges).thenAnswer((_) => sessions.stream);
    when(() => service.currentSession).thenReturn(null);
  });

  tearDown(() {
    sessions.close();
  });

  Future<void> open(WidgetTester tester) => pumpApp(
    tester,
    const MenuPage(),
    overrides: [authServiceProvider.overrideWithValue(service)],
  );

  testWidgets('signed out offers sign in', (tester) async {
    await open(tester);

    expect(find.text(_hint), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsOneWidget);
  });

  testWidgets('a stored session opens the account offline', (tester) async {
    final session = signedIn();
    when(() => service.currentSession).thenReturn(session);
    await open(tester);

    expect(find.text('me@x.com'), findsOneWidget);
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();

    expect(find.byType(AccountPage), findsOneWidget);
  });

  testWidgets('follows signing in and out', (tester) async {
    await open(tester);

    sessions.add(signedIn());
    await tester.pumpAndSettle();
    expect(find.text('me@x.com'), findsOneWidget);

    sessions.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('me@x.com'), findsNothing);
  });

  testWidgets('appearance opens offline', (tester) async {
    await open(tester);

    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();

    expect(find.byType(AppearancePage), findsOneWidget);
  });
}
