import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/auth/data/auth_notifier.dart';
import 'package:flas_/features/auth/data/auth_service.dart';
import 'package:flas_/features/auth/presentation/change_email_page.dart';
import 'package:flas_/features/auth/presentation/change_password_sheet.dart';
import 'package:flas_/features/auth/presentation/verify_password_dialog_gate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  Future<bool> _verified(BuildContext context) async =>
      await showAdaptiveDialog<bool>(
        context: context,
        builder: (_) => const VerifyPasswordDialogGate(),
      ) ==
      true;

  Future<void> _changeEmail(BuildContext context) async {
    if (!await _verified(context) || !context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const ChangeEmailPage(),
      ),
    );
  }

  Future<void> _changePassword(BuildContext context) async {
    if (!await _verified(context) || !context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const ChangePasswordPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authNotifierProvider, (_, session) {
      if (session == null) Navigator.of(context).popUntil((r) => r.isFirst);
    });

    final service = ref.watch(authServiceProvider);
    final errorColor = Theme.of(context).colorScheme.error;

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: SafeArea(
        child: ListView(
          children: [
            ListTile(
              leading: Icon(context.icons.email),
              title: const Text('Email'),
              subtitle: Text(
                ref.watch(authNotifierProvider)?.user.email! ?? '',
              ),
              trailing: Text(
                'Change',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              onTap: () => _changeEmail(context),
            ),
            ListTile(
              leading: Icon(context.icons.password),
              title: const Text('Password'),
              trailing: Text(
                'Change',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              onTap: () => _changePassword(context),
            ),
            Divider(),
            ListTile(
              leading: Icon(context.icons.delete, color: errorColor),
              title: Text(
                'Delete account',
                style: TextStyle(color: errorColor),
              ),
            ),
            ListTile(
              leading: Icon(context.icons.logout),
              title: const Text('Sign out'),
              onTap: () async => await service.signOut(),
            ),
          ],
        ),
      ),
    );
  }
}
