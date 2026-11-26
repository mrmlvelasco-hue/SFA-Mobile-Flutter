import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/outbox.dart';
import '../dashboard/dashboard_screen.dart';
import '../orders/orders_screen.dart';
import '../route_calls/route_call_schedule_screen.dart';
import '../sync/sync_screen.dart';
import 'more_screen.dart';

/// The bottom-navigation tabs of the mockups.
enum ShellTab { home, route, orders, sync, more }

/// Lets a tab send the user to another tab (e.g. Home's sync banner -> Sync).
class ShellController extends ChangeNotifier {
  ShellTab tab = ShellTab.home;

  void go(ShellTab next) {
    if (tab == next) return;
    tab = next;
    notifyListeners();
  }
}

/// App shell once signed in: Home, Route, Orders, Sync, More along the bottom (the mockups'
/// navigation, replacing the RN app's drawer). The RN drawer's other items are under More.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ShellController(),
      child: const _ShellBody(),
    );
  }
}

class _ShellBody extends StatelessWidget {
  const _ShellBody();

  @override
  Widget build(BuildContext context) {
    final shell = context.watch<ShellController>();
    final waiting = context.select<Outbox, int>((o) => o.pendingCount + o.items.where((i) => i.failed).length);
    return Scaffold(
      body: IndexedStack(
        index: shell.tab.index,
        children: const [
          DashboardScreen(),
          RouteCallScheduleScreen(),
          OrdersScreen(),
          SyncScreen(),
          MoreScreen(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFDCE2EC)))),
        child: NavigationBar(
          key: const Key('bottomNav'),
          selectedIndex: shell.tab.index,
          onDestinationSelected: (i) => shell.go(ShellTab.values[i]),
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
            const NavigationDestination(
                icon: Icon(Icons.location_on_outlined), selectedIcon: Icon(Icons.location_on), label: 'Route'),
            const NavigationDestination(
                icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment), label: 'Orders'),
            NavigationDestination(
              icon: Badge(isLabelVisible: waiting > 0, label: Text('$waiting'), child: const Icon(Icons.sync)),
              label: 'Sync',
            ),
            const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
          ],
        ),
      ),
    );
  }
}
