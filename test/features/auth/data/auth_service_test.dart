import 'dart:async';

import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockGoTrueClient extends Mock implements GoTrueClient {}

class MockAuthResponse extends Mock implements AuthResponse {}

class MockUserResponse extends Mock implements UserResponse {}

class MockUser extends Mock implements User {}

class MockSession extends Mock implements Session {}

class MockAuthState extends Mock implements AuthState {}

void main() {
  late MockGoTrueClient auth;
  late AuthService service;

  setUpAll(() => registerFallbackValue(UserAttributes()));

  setUp(() {
    auth = MockGoTrueClient();
    service = AuthService(auth);
  });

  void stubSignUp(Session? session) {
    final response = MockAuthResponse();
    when(() => response.session).thenReturn(session);
    when(
      () => auth.signUp(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async => response);
  }

  void stubSignIn() => when(
    () => auth.signInWithPassword(
      email: any(named: 'email'),
      password: any(named: 'password'),
    ),
  ).thenAnswer((_) async => MockAuthResponse());

  User userWith({String? email, String? newEmail}) {
    final user = MockUser();
    when(() => user.email).thenReturn(email);
    when(() => user.newEmail).thenReturn(newEmail);
    return user;
  }

  void stubUpdateUser(User? user) {
    final response = MockUserResponse();
    when(() => response.user).thenReturn(user);
    when(() => auth.updateUser(any())).thenAnswer((_) async => response);
  }

  UserAttributes sentAttributes() =>
      verify(() => auth.updateUser(captureAny())).captured.single
          as UserAttributes;

  group('sessionChanges', () {
    test('emits the session of each auth state event', () async {
      final controller = StreamController<AuthState>();
      addTearDown(controller.close);
      when(() => auth.onAuthStateChange).thenAnswer((_) => controller.stream);

      final session = MockSession();
      final signedIn = MockAuthState();
      when(() => signedIn.session).thenReturn(session);
      final signedOut = MockAuthState();
      when(() => signedOut.session).thenReturn(null);

      final emitted = <Session?>[];
      final sub = service.sessionChanges.listen(emitted.add);
      addTearDown(sub.cancel);

      controller
        ..add(signedIn)
        ..add(signedOut);
      await pumpEventQueue();

      expect(emitted, hasLength(2));
      expect(emitted[0], same(session));
      expect(emitted[1], isNull);
    });
  });

  group('register', () {
    test('returns true when a session comes back', () async {
      stubSignUp(MockSession());

      expect(await service.register('a@b.co', 'Passw0rd!'), isTrue);
    });

    test('returns false while email confirmation is pending', () async {
      stubSignUp(null);

      expect(await service.register('a@b.co', 'Passw0rd!'), isFalse);
    });

    test('trims the email but not the password', () async {
      stubSignUp(null);

      await service.register('  a@b.co \n', '  Pa ss1!  ');

      verify(() => auth.signUp(email: 'a@b.co', password: '  Pa ss1!  '))
          .called(1);
    });
  });

  group('signIn', () {
    test('trims the email but not the password', () async {
      stubSignIn();

      await service.signIn('  a@b.co ', ' secret ');

      verify(
        () => auth.signInWithPassword(email: 'a@b.co', password: ' secret '),
      ).called(1);
    });
  });

  group('verifyPassword', () {
    test('checks the password against the signed-in account', () async {
      final user = userWith(email: 'me@x.com');
      when(() => auth.currentUser).thenReturn(user);
      stubSignIn();

      await service.verifyPassword('secret');

      verify(
        () => auth.signInWithPassword(email: 'me@x.com', password: 'secret'),
      ).called(1);
    });

    test(
      'fails without contacting the server when nobody is signed in',
      () async {
        when(() => auth.currentUser).thenReturn(null);

        await expectLater(
          service.verifyPassword('secret'),
          throwsA(isA<AuthException>()),
        );

        verifyNever(
          () => auth.signInWithPassword(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        );
      },
    );

    test('does not pass while offline', () async {
      final user = userWith(email: 'me@x.com');
      when(() => auth.currentUser).thenReturn(user);
      when(
        () => auth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(AuthRetryableFetchException(message: 'offline'));

      await expectLater(
        service.verifyPassword('secret'),
        throwsA(isA<AuthRetryableFetchException>()),
      );
    });
  });

  group('changeEmail', () {
    test('sends only the trimmed email', () async {
      stubUpdateUser(userWith(email: 'old@x.com'));

      await service.changeEmail('  new@x.com ');

      final attributes = sentAttributes();
      expect(attributes.email, 'new@x.com');
      expect(attributes.password, isNull);
    });

    test('returns true while the new address awaits confirmation', () async {
      stubUpdateUser(userWith(email: 'old@x.com', newEmail: 'new@x.com'));

      expect(await service.changeEmail('new@x.com'), isTrue);
    });

    test('returns false when the change applied immediately', () async {
      stubUpdateUser(userWith(email: 'new@x.com'));

      expect(await service.changeEmail('new@x.com'), isFalse);
    });
  });

  group('changePassword', () {
    test('sends only the password, untrimmed', () async {
      stubUpdateUser(userWith(email: 'me@x.com'));

      await service.changePassword('  Pa ss1!  ');

      final attributes = sentAttributes();
      expect(attributes.password, '  Pa ss1!  ');
      expect(attributes.email, isNull);
    });
  });

  group('signOut', () {
    test('signs out of the client', () async {
      when(() => auth.signOut()).thenAnswer((_) async {});

      await service.signOut();

      verify(() => auth.signOut()).called(1);
    });

    // Offline, the client clears the session and then fails on the server call.
    test(
      'an offline failure after the session is cleared is ignored',
      () async {
        when(() => auth.signOut()).thenThrow(AuthException('network down'));
        when(() => auth.currentSession).thenReturn(null);

        await service.signOut();
      },
    );

    test('a failure that leaves the session in place is rethrown', () async {
      when(() => auth.signOut()).thenThrow(AuthException('boom'));
      when(() => auth.currentSession).thenReturn(MockSession());

      await expectLater(service.signOut(), throwsA(isA<AuthException>()));
    });

    test('does not pass while offline', () async {
      final user = userWith(email: 'me@x.com');
      when(() => auth.currentUser).thenReturn(user);
      when(
        () => auth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(AuthRetryableFetchException(message: 'offline'));

      await expectLater(
        service.verifyPassword('secret'),
        throwsA(isA<AuthRetryableFetchException>()),
      );
    });
  });
}
