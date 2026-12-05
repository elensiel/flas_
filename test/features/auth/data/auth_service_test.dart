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

  // ---------------------------------------------------------------- helpers

  AuthResponse responseWith(Session? session) {
    final response = MockAuthResponse();
    when(() => response.session).thenReturn(session);
    return response;
  }

  void stubSignUp(AuthResponse response) => when(
    () => auth.signUp(
      email: any(named: 'email'),
      password: any(named: 'password'),
    ),
  ).thenAnswer((_) async => response);

  void stubSignIn([AuthResponse? response]) => when(
    () => auth.signInWithPassword(
      email: any(named: 'email'),
      password: any(named: 'password'),
    ),
  ).thenAnswer((_) async => response ?? responseWith(null));

  UserResponse userResponseWith(User? user) {
    final response = MockUserResponse();
    when(() => response.user).thenReturn(user);
    return response;
  }

  User userWith({String? email, String? newEmail}) {
    final user = MockUser();
    when(() => user.email).thenReturn(email);
    when(() => user.newEmail).thenReturn(newEmail);
    return user;
  }

  UserAttributes capturedAttributes() =>
      verify(() => auth.updateUser(captureAny())).captured.single
          as UserAttributes;

  // --------------------------------------------------------- session getters

  group('currentSession', () {
    test('returns the client session', () {
      final session = MockSession();
      when(() => auth.currentSession).thenReturn(session);

      expect(service.currentSession, same(session));
    });

    test('is null when signed out', () {
      when(() => auth.currentSession).thenReturn(null);

      expect(service.currentSession, isNull);
    });
  });

  group('sessionChanges', () {
    test('maps auth state events to their sessions', () async {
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

    test('forwards stream errors', () async {
      final controller = StreamController<AuthState>();
      addTearDown(controller.close);
      when(() => auth.onAuthStateChange).thenAnswer((_) => controller.stream);

      final future = expectLater(
        service.sessionChanges,
        emitsError(isA<AuthException>()),
      );
      controller.addError(AuthException('refresh failed'));

      await future;
    });
  });

  // ---------------------------------------------------------------- register

  group('register', () {
    test('returns true when a session comes back', () async {
      stubSignUp(responseWith(MockSession()));

      expect(await service.register('a@b.co', 'Passw0rd!'), isTrue);
    });

    test('returns false when email confirmation is still pending', () async {
      stubSignUp(responseWith(null));

      expect(await service.register('a@b.co', 'Passw0rd!'), isFalse);
    });

    test('trims the email and leaves the password untouched', () async {
      stubSignUp(responseWith(null));

      await service.register('  a@b.co \n', '  pass word  ');

      verify(() => auth.signUp(email: 'a@b.co', password: '  pass word  '))
          .called(1);
    });

    test('does not sign in separately', () async {
      stubSignUp(responseWith(MockSession()));

      await service.register('a@b.co', 'Passw0rd!');

      verifyNever(
        () => auth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    test('lets auth errors through', () async {
      when(
        () => auth.signUp(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(
        AuthException('User already registered', code: 'user_already_exists'),
      );

      await expectLater(
        service.register('a@b.co', 'Passw0rd!'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'user_already_exists',
          ),
        ),
      );
    });
  });

  // ------------------------------------------------------------------ signIn

  group('signIn', () {
    test('trims the email and leaves the password untouched', () async {
      stubSignIn();

      await service.signIn('  a@b.co ', ' secret ');

      verify(
        () => auth.signInWithPassword(email: 'a@b.co', password: ' secret '),
      ).called(1);
    });

    test('does not sign up', () async {
      stubSignIn();

      await service.signIn('a@b.co', 'secret');

      verifyNever(
        () => auth.signUp(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    test('lets invalid credentials through', () async {
      when(
        () => auth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(
        AuthException('Invalid login credentials', code: 'invalid_credentials'),
      );

      await expectLater(
        service.signIn('a@b.co', 'wrong'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'invalid_credentials',
          ),
        ),
      );
    });
  });

  // ----------------------------------------------------------------- signOut

  group('signOut', () {
    test('signs out of the client', () async {
      when(() => auth.signOut()).thenAnswer((_) async {});

      await service.signOut();

      verify(() => auth.signOut()).called(1);
    });

    test('lets errors through', () async {
      when(() => auth.signOut()).thenThrow(AuthException('network down'));

      await expectLater(service.signOut(), throwsA(isA<AuthException>()));
    });
  });

  // ---------------------------------------------------------- verifyPassword

  group('verifyPassword', () {
    test('signs in again with the current user email', () async {
      final user = userWith(email: 'me@x.com');
      when(() => auth.currentUser).thenReturn(user);
      stubSignIn();

      await service.verifyPassword('secret');

      verify(
        () => auth.signInWithPassword(email: 'me@x.com', password: 'secret'),
      ).called(1);
    });

    test('throws "Not signed in" without a current user', () async {
      when(() => auth.currentUser).thenReturn(null);

      await expectLater(
        service.verifyPassword('secret'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Not signed in',
          ),
        ),
      );
      verifyNever(
        () => auth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    test('throws "Not signed in" when the user has no email', () async {
      final user = userWith(email: null);
      when(() => auth.currentUser).thenReturn(user);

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
    });

    test('lets a wrong password through', () async {
      final user = userWith(email: 'me@x.com');
      when(() => auth.currentUser).thenReturn(user);
      when(
        () => auth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(
        AuthException('Invalid login credentials', code: 'invalid_credentials'),
      );

      await expectLater(
        service.verifyPassword('wrong'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'invalid_credentials',
          ),
        ),
      );
    });
  });

  // ------------------------------------------------------------- changeEmail

  group('changeEmail', () {
    test('sends the trimmed email as the only attribute', () async {
      when(
        () => auth.updateUser(any()),
      ).thenAnswer((_) async => userResponseWith(userWith(email: 'old@x.com')));

      await service.changeEmail('  new@x.com ');

      final attributes = capturedAttributes();
      expect(attributes.email, 'new@x.com');
      expect(attributes.password, isNull);
    });

    test('returns true while the new address awaits confirmation', () async {
      when(() => auth.updateUser(any())).thenAnswer(
        (_) async => userResponseWith(
          userWith(email: 'old@x.com', newEmail: 'new@x.com'),
        ),
      );

      expect(await service.changeEmail('new@x.com'), isTrue);
    });

    test('returns false when the change applied immediately', () async {
      when(
        () => auth.updateUser(any()),
      ).thenAnswer((_) async => userResponseWith(userWith(email: 'new@x.com')));

      expect(await service.changeEmail('new@x.com'), isFalse);
    });

    test('returns false when the response has no user', () async {
      when(() => auth.updateUser(any()))
          .thenAnswer((_) async => userResponseWith(null));

      expect(await service.changeEmail('new@x.com'), isFalse);
    });

    test('lets auth errors through', () async {
      when(() => auth.updateUser(any())).thenThrow(
        AuthException('rate limited', code: 'over_request_rate_limit'),
      );

      await expectLater(
        service.changeEmail('new@x.com'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'over_request_rate_limit',
          ),
        ),
      );
    });
  });

  // ---------------------------------------------------------- changePassword

  group('changePassword', () {
    test('sends the password untouched as the only attribute', () async {
      when(
        () => auth.updateUser(any()),
      ).thenAnswer((_) async => userResponseWith(userWith(email: 'me@x.com')));

      await service.changePassword('  Pa ss1!  ');

      final attributes = capturedAttributes();
      expect(attributes.password, '  Pa ss1!  ');
      expect(attributes.email, isNull);
    });

    test('lets a reused password error through', () async {
      when(() => auth.updateUser(any()))
          .thenThrow(AuthException('same password', code: 'same_password'));

      await expectLater(
        service.changePassword('Passw0rd!'),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'same_password'),
        ),
      );
    });
  });
}
