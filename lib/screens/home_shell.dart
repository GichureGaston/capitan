import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../app_bloc.dart';
import 'coral_screen.dart';
import 'dashboard_screen.dart';
import 'fish_screen.dart';
import 'location_sheet.dart';
import 'spots_screen.dart';
import 'tides_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin {
  int _tab = 0;
  late final AnimationController _fadeController;
  late final Animation<double> _fade;

  static const _titles = [
    'Capitán',
    'Tides & sea',
    'Swim & dive spots',
    'Fish guide',
    'Coral guide',
  ];

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: 1,
    );
    _fade = CurvedAnimation(parent: _fadeController, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  void _openLocationSheet() {
    showLocationSheet(context);
  }

  void _selectTab(int index) {
    if (index == _tab) return;
    setState(() {
      _tab = index;
    });
    _fadeController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final locationName = context.watch<AppBloc>().state.location?.name;

    final screens = <Widget>[
      const DashboardScreen(),
      const TidesScreen(),
      SpotsScreen(onUseSpot: () => _selectTab(0)),
      const FishScreen(),
      const CoralScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _titles[_tab],
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: TextButton.icon(
              onPressed: _openLocationSheet,
              icon: const Icon(Icons.place, size: 18),
              label: Text(
                locationName ?? 'Set location',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ),
        ],
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
      ),
      body: FadeTransition(
        opacity: _fade,
        child: IndexedStack(index: _tab, children: screens),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Now',
          ),
          NavigationDestination(
            icon: Icon(Icons.waves_outlined),
            selectedIcon: Icon(Icons.waves),
            label: 'Tides',
          ),
          NavigationDestination(
            icon: Icon(Icons.beach_access_outlined),
            selectedIcon: Icon(Icons.beach_access),
            label: 'Spots',
          ),
          NavigationDestination(
            icon: Icon(Icons.set_meal_outlined),
            selectedIcon: Icon(Icons.set_meal),
            label: 'Fish',
          ),
          NavigationDestination(
            icon: Icon(Icons.filter_vintage_outlined),
            selectedIcon: Icon(Icons.filter_vintage),
            label: 'Coral',
          ),
        ],
      ),
    );
  }
}
