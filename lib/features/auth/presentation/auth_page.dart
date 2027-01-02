import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/validators.dart';
import 'package:flas_/core/widgets/password_field.dart';
import 'package:flas_/features/auth/data/auth_notifier.dart';
import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/auth_errors.dart';
import 'package:flas_/features/auth/presentation/password_rules.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthPage extends ConsumerStatefulWidget {
  const AuthPage({super.key});

  @override
  ConsumerState<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends ConsumerState<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _confirmPasswordKey = GlobalKey<FormFieldState<String>>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isRegister = false;
  bool _loading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final service = ref.read(authServiceProvider);
      if (_isRegister) {
        await service.register(
          _emailController.text.trim(),
          _passwordController.text,
        );
      } else {
        await service.signIn(
          _emailController.text.trim(),
          _passwordController.text,
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(
          () => _errorMessage = e.code == 'invalid_credentials'
              ? e.message
              : authMessage(e),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggleMode() => setState(() {
    setState(() => _errorMessage = null);

    // cache typed
    final emailTmp = _emailController.text.trim();
    final passwordTmp = _passwordController.text;

    // re apply text fields
    _isRegister = !_isRegister;
    _formKey.currentState?.reset();
    _emailController.text = emailTmp;
    _passwordController.text = passwordTmp;

    // validate if user started filling up
    if (_emailController.text.isNotEmpty ||
        _passwordController.text.isNotEmpty) {
      _formKey.currentState?.validate();
    }
  });

  @override
  Widget build(BuildContext context) {
    ref.listen(authNotifierProvider, (_, session) {
      if (session != null) Navigator.of(context).popUntil((r) => r.isFirst);
    });

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              padding: .all(AppSpacing.extraLarge),
              child: Column(
                spacing: AppSpacing.extraLarge,
                children: [_form(), _actionButtons()],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _form() => Form(
    key: _formKey,
    child: AutofillGroup(
      child: Column(
        crossAxisAlignment: .stretch,
        spacing: AppSpacing.medium,
        children: [
          TextFormField(
            controller: _emailController,
            decoration: const InputDecoration(labelText: 'Email'),
            validator: validateEmail,
            autovalidateMode: .onUserInteraction,
            keyboardType: .emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          PasswordField(
            controller: _passwordController,
            validator: validateNewPassword,
            autofillHints: [
              (_isRegister
                  ? AutofillHints.newPassword
                  : AutofillHints.password),
            ],
            onFieldSubmitted: (_) => _loading ? null : _submit(),
          ),
          if (_isRegister) ...[
            PasswordRuleTiles(passwordController: _passwordController),
            PasswordField(
              key: _confirmPasswordKey,
              controller: _confirmPasswordController,
              labelText: 'Confirm password',
              validator: (value) => value == _passwordController.text
                  ? null
                  : 'Passwords do not match',
              autofillHints: [
                (_isRegister
                    ? AutofillHints.newPassword
                    : AutofillHints.password),
              ],
              onFieldSubmitted: (_) => _loading ? null : _submit(),
            ),
          ],
          if (_errorMessage != null)
            Text(
              '$_errorMessage',
              textAlign: .center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
  );

  Widget _actionButtons() => Column(
    crossAxisAlignment: .stretch,
    spacing: AppSpacing.small,
    children: [
      FilledButton(
        onPressed: _loading ? null : _submit,
        child: _loading
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator.adaptive(strokeWidth: 2),
              )
            : Text(_isRegister ? 'Register' : 'Sign in'),
      ),
      TextButton(
        onPressed: _toggleMode,
        child: Text(
          _isRegister ? 'Have an account? Sign in' : 'No account? Register',
        ),
      ),
    ],
  );
}
