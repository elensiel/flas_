import 'package:flas_/features/sync/presentation/sync_error_message.dart';
import 'package:flas_/features/sync/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class SyncErrorListener extends ConsumerWidget {
  const SyncErrorListener({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(syncFailureProvider, (_, failure) {
      if (failure == null) return;
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(syncErrorMessage(failure.error)),
            behavior: .floating,
          ),
        );
    });
    return child;
  }
}
