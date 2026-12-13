import 'dart:async';

import 'package:flas_/features/auth/data/auth_notifier.dart';
import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockAuthService extends Mock implements AuthService {}

class MockSession extends Mock implements Session {}

void main() {
  late MockAuthService service;
  late StreamController<Session?> sessions;

  setUp(() {
    service = MockAuthService();
    sessions = StreamController<Session?>.broadcast();

    when(() => service.sessionChanges).thenAnswer((_) => sessions.stream);
    when(() => service.currentSession).thenReturn(null);
  });

  tearDown(() => sessions.close());

  ProviderContainer makeContainer() {
    final container = ProviderContainer(
      overrides: [authServiceProvider.overrideWithValue(service)],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('initial state', () {
    test('is null when nobody is signed in', () {
      expect(makeContainer().read(authNotifierProvider), isNull);
    });

    test('is the stored session when the user is already signed in', () {
      final session = MockSession();
      when(() => service.currentSession).thenReturn(session);

      expect(makeContainer().read(authNotifierProvider), same(session));
    });
  });

  group('session changes', () {
    test('signing in sets the session and signing out clears it', () async {
      final container = makeContainer();
      container.read(authNotifierProvider);
      final session = MockSession();

      sessions.add(session);
      await pumpEventQueue();
      expect(container.read(authNotifierProvider), same(session));

      sessions.add(null);
      await pumpEventQueue();
      expect(container.read(authNotifierProvider), isNull);
    });

    test('listeners see every change in order', () async {
      final a = MockSession();
      final b = MockSession();
      final container = makeContainer();
      container.read(authNotifierProvider);
      final states = <Session?>[];
      container.listen(authNotifierProvider, (_, next) => states.add(next));

      sessions
        ..add(a)
        ..add(null)
        ..add(b);
      await pumpEventQueue();

      expect(states, hasLength(3));
      expect(states[0], same(a));
      expect(states[1], isNull);
      expect(states[2], same(b));
    });

    // A failed token refresh, for example while offline, makes the auth
    // client emit an error on this stream. Without an error handler it
    // becomes an uncaught exception.
    test(
      'a stream error keeps the session and later events still apply',
      () async {
        final session = MockSession();
        final next = MockSession();
        when(() => service.currentSession).thenReturn(session);
        final container = makeContainer();
        container.read(authNotifierProvider);

        sessions.addError(AuthException('refresh failed'));
        await pumpEventQueue();
        expect(container.read(authNotifierProvider), same(session));

        sessions.add(next);
        await pumpEventQueue();
        expect(container.read(authNotifierProvider), same(next));
      },
    );
  });

  test(
    'stops listening to the service when the container is disposed',
    () async {
      final container = ProviderContainer(
        overrides: [authServiceProvider.overrideWithValue(service)],
      );
      container.read(authNotifierProvider);
      expect(sessions.hasListener, isTrue);

      container.dispose();
      await pumpEventQueue();

      expect(sessions.hasListener, isFalse);
    },
  );
}
