import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/auth/data/auth_notifier.dart';
import 'package:flas_/features/auth/presentation/account_page.dart';
import 'package:flas_/features/auth/presentation/auth_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MenuPage extends ConsumerWidget {
  const MenuPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authNotifierProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Menu')),
      body: ListView(
        children: [
          ListTile(
            leading: Icon(context.icons.person),
            title: Text(session == null ? 'Sign in' : 'Account'),
            subtitle: Text(
              ref.watch(authNotifierProvider)?.user.email ??
                  'Sync your decks across devices',
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => session == null ? AuthPage() : AccountPage(),
              ),
            ),
          ),
          ListTile(
            leading: Icon(context.icons.palette),
            title: const Text('Appearance'),
            onTap: () {},
          ),
        ],
      ),
    );
  }
}
