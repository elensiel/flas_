import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/widgets/password_field.dart';
import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/auth_errors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class VerifyPasswordDialogGate extends ConsumerStatefulWidget {
  const VerifyPasswordDialogGate({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _VerifyPasswordDialogGateState();
}

class _VerifyPasswordDialogGateState
    extends ConsumerState<VerifyPasswordDialogGate> {
  final _controller = TextEditingController();

  bool _loading = false;
  String? _errorMessage;

  void _submit() async {
    setState(() => _loading = true);
    try {
      await ref.read(authServiceProvider).verifyPassword(_controller.text);
      if (mounted) Navigator.pop(context, true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorMessage = authMessage(e));
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Could not verify if its you.'
              'Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog.adaptive(
      title: const Text('User verification'),
      content: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        spacing: AppSpacing.medium,
        children: [
          Text(
            'Enter your password to confirm it is you.',
            style: theme.textTheme.bodyLarge,
          ),
          PasswordField(
            controller: _controller,
            validator: (value) => value!.isEmpty ? 'Required' : null,
            onFieldSubmitted: (_) => _loading ? null : _submit(),
          ),
          if (_errorMessage != null)
            Text(
              '$_errorMessage',
              style: TextStyle(
                color: theme.colorScheme.error,
                fontSize: theme.textTheme.bodyLarge?.fontSize,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _loading ? null : _submit,
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}
