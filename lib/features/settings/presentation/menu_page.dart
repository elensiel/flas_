import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/auth/presentation/auth_page.dart';
import 'package:flas_/features/auth/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MenuPage extends ConsumerWidget {
  const MenuPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(authServiceProvider);
    final session = ref.watch(authNotifierProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Menu')),
      body: ListView(
        children: [
          ListTile(
            leading: Icon(context.icons.person),
            title: Text(session == null ? 'Sign in' : 'Account'),
            subtitle: Text(
              session == null
                  ? 'Sync your decks across devices'
                  : service.getCurrentUserEmail() ?? '',
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AuthPage()),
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
