import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/core/widgets/clearable_text_field.dart';
import 'package:flas_/features/auth/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              subtitle: Text(service.getCurrentUserEmail()!),
              trailing: const Text('Change'),
            ),
            ListTile(
              leading: Icon(context.icons.password),
              title: const Text('Password'),
              trailing: const Text('Change'),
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
            ),
          ],
        ),
      ),
    );
  }
}
