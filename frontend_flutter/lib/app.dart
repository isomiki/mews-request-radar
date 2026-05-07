import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/debug_screen.dart';
import 'screens/request_detail_screen.dart';
import 'screens/requests_screen.dart';
import 'screens/simulation_screen.dart';
import 'state/app_state.dart';

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    // Watch for pending nav requests (notifications) and route to detail.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final app = context.read<AppState>();
      app.addListener(_handlePendingNav);
    });
  }

  @override
  void dispose() {
    context.read<AppState>().removeListener(_handlePendingNav);
    super.dispose();
  }

  void _handlePendingNav() {
    final app = context.read<AppState>();
    final id = app.consumePendingNav();
    if (id == null) return;
    final navState = _navKey.currentState;
    if (navState == null) return;
    // Pop any open detail and push the requested one.
    navState.popUntil((r) => r.isFirst);
    navState.push(
      MaterialPageRoute(builder: (_) => RequestDetailScreen(id: id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Review Radar',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.light,
      ),
      navigatorKey: _navKey,
      home: Scaffold(
        body: IndexedStack(
          index: _tabIndex,
          children: const [RequestsScreen(), SimulationScreen(), DebugScreen()],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.list_alt),
              label: 'Requests',
            ),
            NavigationDestination(icon: Icon(Icons.tune), label: 'Simulation'),
            NavigationDestination(icon: Icon(Icons.bug_report), label: 'Debug'),
          ],
        ),
      ),
    );
  }
}
