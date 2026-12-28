import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/appearance/presentation/appearance_page.dart';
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
          _tile(
            context,
            icon: context.icons.person,
            title: session == null ? 'Sign in' : 'Account',
            subtitle: session?.user.email ?? 'Sync your decks across devices',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    session == null ? const AuthPage() : const AccountPage(),
              ),
            ),
          ),
          _tile(
            context,
            icon: context.icons.palette,
            title: 'Appearance',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AppearancePage()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    final textTheme = Theme.of(context).textTheme;

    return ListTile(
      minTileHeight: 72,
      leading: Icon(icon),
      title: Text(
        title,
        style: TextStyle(fontSize: textTheme.titleLarge?.fontSize),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              style: TextStyle(fontSize: textTheme.titleMedium?.fontSize),
            ),
      onTap: onTap,
    );
  }
}
