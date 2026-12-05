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

  // ---------------------------------------------------------------- helpers

  ProviderContainer makeContainer() {
    final container = ProviderContainer(
      overrides: [authServiceProvider.overrideWithValue(service)],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// Reads the provider once so it is built, then records every change.
  List<Session?> track(ProviderContainer container) {
    container.read(authNotifierProvider);
    final states = <Session?>[];
    container.listen(authNotifierProvider, (_, next) => states.add(next));
    return states;
  }

  // ------------------------------------------------------------ initial state

  group('initial state', () {
    test('is null when there is no stored session', () {
      final container = makeContainer();

      expect(container.read(authNotifierProvider), isNull);
    });

    test('is the stored session when the user is already signed in', () {
      final session = MockSession();
      when(() => service.currentSession).thenReturn(session);
      final container = makeContainer();

      expect(container.read(authNotifierProvider), same(session));
    });
  });

  // ----------------------------------------------------------- session stream

  group('session changes', () {
    test('signing in sets the session', () async {
      final container = makeContainer();
      container.read(authNotifierProvider);
      final session = MockSession();

      sessions.add(session);
      await pumpEventQueue();

      expect(container.read(authNotifierProvider), same(session));
    });

    test('signing out clears the session', () async {
      final session = MockSession();
      when(() => service.currentSession).thenReturn(session);
      final container = makeContainer();
      container.read(authNotifierProvider);

      sessions.add(null);
      await pumpEventQueue();

      expect(container.read(authNotifierProvider), isNull);
    });

    test('a refreshed session replaces the previous one', () async {
      final first = MockSession();
      final refreshed = MockSession();
      when(() => service.currentSession).thenReturn(first);
      final container = makeContainer();
      container.read(authNotifierProvider);

      sessions.add(refreshed);
      await pumpEventQueue();

      expect(container.read(authNotifierProvider), same(refreshed));
    });

    test('listeners see every change in order', () async {
      final a = MockSession();
      final b = MockSession();
      final container = makeContainer();
      final states = track(container);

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

    // A failed token refresh (for example while offline) makes the auth
    // client emit an error on this stream. The notifier has no onError, so
    // the error is thrown into the zone as an uncaught exception.
    test('a stream error neither crashes nor changes the session', () async {
      final session = MockSession();
      when(() => service.currentSession).thenReturn(session);
      final container = makeContainer();
      container.read(authNotifierProvider);

      sessions.addError(AuthException('refresh failed'));
      await pumpEventQueue();

      expect(container.read(authNotifierProvider), same(session));
    });

    test('keeps working after a stream error', () async {
      final container = makeContainer();
      container.read(authNotifierProvider);
      final session = MockSession();

      sessions.addError(AuthException('refresh failed'));
      await pumpEventQueue();
      sessions.add(session);
      await pumpEventQueue();

      expect(container.read(authNotifierProvider), same(session));
    });
  });

  // ---------------------------------------------------------------- lifecycle

  group('lifecycle', () {
    test('subscribes to the service once', () {
      final container = makeContainer();

      container.read(authNotifierProvider);
      container.read(authNotifierProvider);
      container.read(authNotifierProvider);

      verify(() => service.sessionChanges).called(1);
    });

    test('cancels the subscription when the container is disposed', () async {
      final container = ProviderContainer(
        overrides: [authServiceProvider.overrideWithValue(service)],
      );
      container.read(authNotifierProvider);
      expect(sessions.hasListener, isTrue);

      container.dispose();
      await pumpEventQueue();

      expect(sessions.hasListener, isFalse);
    });

    test('events after disposal are ignored without errors', () async {
      final container = ProviderContainer(
        overrides: [authServiceProvider.overrideWithValue(service)],
      );
      container.read(authNotifierProvider);
      container.dispose();

      sessions.add(MockSession());
      await pumpEventQueue();
    });
  });
}
