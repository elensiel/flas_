import 'package:flas_/core/constants.dart';
import 'package:flas_/features/auth/presentation/password_rules.dart';
import 'package:flas_/features/auth/providers.dart';
import 'package:flas_/core/widgets/clearable_text_field.dart';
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
  bool _busy = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;

    setState(() {
      _busy = true;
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
      if (mounted) setState(() => _errorMessage = e.message);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e'), behavior: .floating));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleMode() => setState(() {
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
              padding: const .all(screenMargin),
              child: Column(children: [_form(), _actionButtons()]),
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
        children: [
          ClearableTextField(
            controller: _emailController,
            labelText: 'Email',
            validator: (value) => (value?.isEmpty == true)
                ? 'Required'
                : RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                      .hasMatch((value ?? '').trim())
                ? null
                : 'Invalid email',
            autovalidateMode: .onUserInteraction,
            keyboardType: .emailAddress,
            autofillHints: [AutofillHints.email],
          ),
          ClearableTextField(
            controller: _passwordController,
            labelText: 'Password',
            validator: validateNewPassword,
            autovalidateMode: .onUserInteraction,
            autofillHints: [
              (_isRegister
                  ? AutofillHints.newPassword
                  : AutofillHints.password),
            ],
            obscureText: true,
            maxLength: 72,
            buildCounter: (
              _, {
              required currentLength,
              required isFocused,
              maxLength,
            }) => null,
          ),
          if (_isRegister) ...[
            PasswordRuleTiles(passwordController: _passwordController),
            ClearableTextField(
              controller: _confirmPasswordController,
              labelText: 'Confirm Password',
              fieldKey: _confirmPasswordKey,
              validator: (value) => value == _passwordController.text
                  ? null
                  : 'Passwords do not match',
              autovalidateMode: .onUserInteraction,
              autofillHints: [
                (_isRegister
                    ? AutofillHints.newPassword
                    : AutofillHints.password),
              ],
              obscureText: true,
            ),
          ],
          if (_errorMessage != null)
            Text(
              '$_errorMessage',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
  );

  Widget _actionButtons() => Column(
    crossAxisAlignment: .stretch,
    children: [
      FilledButton(
        onPressed: _submit,
        child: _busy
            ? const SizedBox(child: CircularProgressIndicator.adaptive())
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
