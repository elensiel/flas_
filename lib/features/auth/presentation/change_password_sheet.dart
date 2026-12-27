import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/widgets/password_field.dart';
import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/auth_errors.dart';
import 'package:flas_/features/auth/presentation/password_rules.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _loading = false;
  String? _errorMessage;

  void _submit() async {
    if (!mounted || !_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(authServiceProvider)
          .changePassword(_newPasswordController.text);
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Password updated.')));
      Navigator.pop(context);
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorMessage = authMessage(e));
    } catch (_) {
      if (mounted) setState(() => _errorMessage = 'Network error.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: .all(AppSpacing.screen),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: .min,
                crossAxisAlignment: .stretch,
                spacing: AppSpacing.medium,
                children: [
                  PasswordField(
                    controller: _newPasswordController,
                    labelText: 'New password',
                    validator: validateNewPassword,
                    autofillHints: const [AutofillHints.newPassword],
                  ),
                  PasswordRuleTiles(passwordController: _newPasswordController),
                  PasswordField(
                    controller: _confirmPasswordController,
                    labelText: 'Confirm password',
                    validator: (value) => value != _newPasswordController.text
                        ? 'Passwords do not match'
                        : null,
                    autofillHints: const [AutofillHints.newPassword],
                    onFieldSubmitted: (_) => _loading ? null : _submit(),
                  ),
                  if (_errorMessage != null)
                    Text(
                      '$_errorMessage',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  FilledButton(
                    onPressed: _loading ? null : _submit,
                    child: const Text('Update'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
