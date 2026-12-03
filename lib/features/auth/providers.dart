import 'package:flas_/features/auth/data/auth_notifier.dart';
import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final authNotifierProvider = NotifierProvider<AuthNotifier, Session?>(
  AuthNotifier.new,
);
final authServiceProvider = Provider((ref) => AuthService());
