import 'package:flas_/core/theme/theme_context.dart';
import 'package:flas_/features/decks/presentation/deck_list_page.dart';
import 'package:flas_/features/settings/presentation/menu_page.dart';
import 'package:material_ui/material_ui.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int currentPageIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: currentPageIndex,
        children: [DeckListPage(), MenuPage()],
      ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: currentPageIndex,
        onDestinationSelected: (int index) =>
            setState(() => currentPageIndex = index),
        destinations: [
          NavigationDestination(
            icon: Icon(context.icons.style),
            label: 'Decks',
          ),
          NavigationDestination(icon: Icon(context.icons.menu), label: 'Menu'),
        ],
      ),
    );
  }
}
