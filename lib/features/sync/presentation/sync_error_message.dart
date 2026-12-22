import 'dart:async';
import 'dart:io';

import 'package:http/http.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String syncErrorMessage(Object error) => switch (error) {
  SocketException() ||
  TimeoutException() ||
  ClientException() ||
  AuthRetryableFetchException() =>
    'No connection. Your changes will sync when you are back online.',
  _ => 'Sync failed: $error',
};
