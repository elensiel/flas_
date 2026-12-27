import 'package:flas_/core/theme/component_themes.dart';
import 'package:flas_/core/validators.dart';
import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/auth_errors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChangeEmailPage extends ConsumerStatefulWidget {
  const ChangeEmailPage({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _ChangeEmailPageState();
}

class _ChangeEmailPageState extends ConsumerState<ChangeEmailPage> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  bool _loading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() async {
    if (!mounted || !_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final pending = await ref
          .read(authServiceProvider)
          .changeEmail(_controller.text);
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pending
                ? 'Check your inbox to confirm the new email'
                : 'Email updated',
          ),
        ),
      );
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change email')),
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
                  TextFormField(
                    controller: _controller,
                    decoration: const InputDecoration(labelText: 'New email'),
                    validator: validateEmail,
                    autovalidateMode: .onUserInteraction,
                    keyboardType: .emailAddress,
                    autofillHints: const [AutofillHints.email],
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
