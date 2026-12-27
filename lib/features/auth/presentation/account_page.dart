import 'package:flas_/core/theme/component_themes.dart';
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

    final session = ref.watch(authNotifierProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: SafeArea(
        child: ListView(
          children: [
            _tile(
              context,
              icon: context.icons.email,
              title: 'Email',
              subtitle: session?.user.email ?? '',
              trailing: 'Change',
              onTap: () => _changeEmail(context),
            ),
            _tile(
              context,
              icon: context.icons.password,
              title: 'Password',
              trailing: 'Change',
              onTap: () => _changePassword(context),
            ),
            const Divider(),
            _tile(
              context,
              icon: context.icons.delete,
              title: 'Delete account',
              destructive: true,
              onTap: () {},
            ),
            _tile(
              context,
              icon: context.icons.logout,
              title: 'Sign out',
              onTap: () => ref.read(authServiceProvider).signOut(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    String? trailing,
    bool destructive = false,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final colors = destructive ? theme.colorScheme.error : null;

    return ListTile(
      minTileHeight: 64,
      leading: Icon(icon, color: colors),
      title: Text(title, style: TextStyle(color: colors)),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: trailing == null
          ? null
          : Text(trailing, style: theme.textTheme.labelLarge),
      onTap: onTap,
    );
  }
}
