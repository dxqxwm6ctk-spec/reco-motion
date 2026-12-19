import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../services/project_store.dart';
import '../theme.dart';
import 'home_screen.dart';

/// Bottom tab bar: Edit, Templates, Inbox, Me.
class RootScreen extends StatefulWidget {
  const RootScreen({super.key, required this.store});

  final ProjectStore store;

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final pages = [
      HomeScreen(store: widget.store),
      _ComingSoon(title: l.tabTemplates, icon: Icons.grid_view, note: l.comingSoon),
      _ComingSoon(title: l.tabInbox, icon: Icons.notifications_none, note: l.comingSoon),
      _ComingSoon(title: l.tabMe, icon: Icons.person_outline, note: l.comingSoon),
    ];

    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.content_cut), label: l.tabEdit),
          NavigationDestination(icon: const Icon(Icons.grid_view), label: l.tabTemplates),
          NavigationDestination(icon: const Icon(Icons.notifications_none), label: l.tabInbox),
          NavigationDestination(icon: const Icon(Icons.person_outline), label: l.tabMe),
        ],
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.title, required this.icon, required this.note});

  final String title;
  final IconData icon;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: KadrColors.accent),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(note, style: const TextStyle(color: KadrColors.textSecondary)),
        ],
      ),
    );
  }
}
