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
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Menu')),
      body: ListView(
        children: [
          ListTile(
            leading: Icon(context.icons.person),
            title: Text(
              session == null ? 'Sign in' : 'Account',
              style: TextStyle(fontSize: textTheme.titleLarge?.fontSize),
            ),
            subtitle: Text(
              ref.watch(authNotifierProvider)?.user.email ??
                  'Sync your decks across devices',
              style: TextStyle(fontSize: textTheme.titleMedium?.fontSize),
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
            title: Text(
              'Appearance',
              style: TextStyle(fontSize: textTheme.titleLarge?.fontSize),
            ),
            onTap: () {},
          ),
        ],
      ),
    );
  }
}
