import 'package:flas_/features/auth/presentation/auth_errors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('a network failure does not show the raw exception', () {
    final error = AuthRetryableFetchException(
      message: 'ClientException with SocketException: Failed host lookup',
    );

    expect(
      authMessage(error),
      'Could not reach the server. Check your connection.',
    );
  });

  test('known codes get their own message', () {
    final cases = {
      'invalid_credentials': 'Current password is incorrect',
      'same_password': 'New password must be different',
      'over_request_rate_limit': 'Too many attempts. Try again later',
      'over_email_send_rate_limit': 'Too many attempts. Try again later',
    };

    cases.forEach((code, message) {
      expect(authMessage(AuthException('raw', code: code)), message);
    });
  });

  test('other errors keep the server message', () {
    expect(authMessage(AuthException('Email taken')), 'Email taken');
  });
}
