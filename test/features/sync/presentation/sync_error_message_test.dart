import 'dart:async';
import 'dart:io';

import 'package:flas_/features/sync/presentation/sync_error_message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('every network failure gets the offline message', () {
    for (final error in [
      const SocketException('x'),
      TimeoutException('x'),
      ClientException('x'),
      AuthRetryableFetchException(message: 'x'),
    ]) {
      expect(
        syncErrorMessage(error),
        startsWith('No connection.'),
        reason: '${error.runtimeType}',
      );
    }
  });

  test('a server rejection is not reported as being offline', () {
    final message = syncErrorMessage(const PostgrestException(message: 'boom'));

    expect(message, startsWith('Sync failed: '));
    expect(message, contains('boom'));
  });
}
