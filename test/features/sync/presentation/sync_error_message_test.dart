import 'dart:async';
import 'dart:io';

import 'package:flas_/features/sync/presentation/sync_error_message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const offline =
      'No connection. Your changes will sync when you are back online.';

  test('network failures get the short offline message', () {
    expect(syncErrorMessage(const SocketException('x')), offline);
    expect(syncErrorMessage(TimeoutException('x')), offline);
    expect(
      syncErrorMessage(AuthRetryableFetchException(message: 'x')),
      offline,
    );
  });

  test('other errors show their own text', () {
    expect(syncErrorMessage(StateError('boom')), contains('boom'));
    expect(syncErrorMessage(StateError('boom')), startsWith('Sync failed: '));
  });
}
