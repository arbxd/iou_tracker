import 'package:material_ui/material_ui.dart';

import 'dashboard_screen.dart';
import '../people/people_list_screen.dart';
import '../settings/settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0});

  /// Tab shown first: 0 Dashboard, 1 People, 2 Settings.
  final int initialIndex;

  /// From this width a navigation rail replaces the bottom bar.
  static const railBreakpoint = 720.0;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _currentIndex = widget.initialIndex;

  final _pages = const [
    DashboardScreen(),
    PeopleListScreen(),
    SettingsScreen(),
  ];

  static const _destinations = [
    (
      Icons.space_dashboard_outlined,
      Icons.space_dashboard_rounded,
      'Dashboard',
    ),
    (Icons.people_outline_rounded, Icons.people_rounded, 'People'),
    (Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
  ];

  void _select(int i) => setState(() => _currentIndex = i);

  @override
  Widget build(BuildContext context) {
    final body = IndexedStack(index: _currentIndex, children: _pages);
    final wide = MediaQuery.sizeOf(context).width >= HomeShell.railBreakpoint;
    if (wide) {
      return Scaffold(
        body: SafeArea(
          right: false,
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: _currentIndex,
                onDestinationSelected: _select,
                labelType: NavigationRailLabelType.all,
                groupAlignment: -0.9,
                destinations: [
                  for (final (icon, selected, label) in _destinations)
                    NavigationRailDestination(
                      icon: Icon(icon),
                      selectedIcon: Icon(selected),
                      label: Text(label),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _select,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          for (final (icon, selected, label) in _destinations)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selected),
              label: label,
            ),
        ],
      ),
    );
  }
}
