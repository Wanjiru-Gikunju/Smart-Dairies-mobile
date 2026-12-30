import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/screens/login_screen.dart';
import '../../features/branches/screens/branch_day_screen.dart';
import '../../features/branches/screens/transfer_mala_screens.dart';
import '../../features/collection/screens/milk_entry_screen.dart';
import '../../features/deliveries/screens/delivery_screen.dart';
import '../../features/farmers/screens/farmer_screens.dart';
import '../../features/money/screens/money_screens.dart';
import '../../features/month/screens/month_screens.dart';
import '../../features/today/screens/today_screen.dart';
import '../providers/providers.dart';

/// Tells go_router to re-check the sign-in redirect when sign-in changes.
class _AuthListenable extends ChangeNotifier {
  _AuthListenable(Ref ref) {
    ref.listen<AuthState>(authProvider, (_, _) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthListenable(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/today',
    refreshListenable: refresh,
    redirect: (context, state) {
      final status = ref.read(authProvider).status;
      final atLogin = state.matchedLocation == '/login';
      if (status == AuthStatus.checking) return atLogin ? null : '/login';
      if (status == AuthStatus.signedOut) return atLogin ? null : '/login';
      if (atLogin) return '/today';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/today', builder: (_, _) => const TodayScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/farmers', builder: (_, _) => const FarmersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/money', builder: (_, _) => const MoneyScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/month', builder: (_, _) => const MonthScreen())]),
        ],
      ),
      GoRoute(path: '/milk/:session', builder: (_, s) => MilkEntryScreen(session: s.pathParameters['session']!)),
      GoRoute(path: '/delivery/:session', builder: (_, s) => DeliveryScreen(session: s.pathParameters['session']!)),
      GoRoute(path: '/branches', builder: (_, _) => const BranchesScreen()),
      GoRoute(path: '/branch/:branchId', builder: (_, s) => BranchDayScreen(branchId: s.pathParameters['branchId']!)),
      GoRoute(path: '/transfer', builder: (_, _) => const TransferScreen()),
      GoRoute(path: '/mala/:branchId', builder: (_, s) => MalaScreen(branchId: s.pathParameters['branchId']!)),
      GoRoute(path: '/money/add', builder: (_, _) => const AddExpenseScreen()),
      GoRoute(path: '/prepaid', builder: (_, _) => const PrepaidScreen()),
      GoRoute(path: '/farmer/:farmerId', builder: (_, s) => FarmerScreen(farmerId: s.pathParameters['farmerId']!)),
      GoRoute(path: '/rates', builder: (_, _) => const RatesScreen()),
      GoRoute(
        path: '/slip/:farmerId/:year/:month',
        builder: (_, s) => SlipScreen(
          farmerId: s.pathParameters['farmerId']!,
          year: int.parse(s.pathParameters['year']!),
          month: int.parse(s.pathParameters['month']!),
        ),
      ),
    ],
  );
});

class _HomeShell extends StatelessWidget {
  const _HomeShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.wb_sunny_outlined), selectedIcon: Icon(Icons.wb_sunny_rounded), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.people_alt_outlined), selectedIcon: Icon(Icons.people_alt_rounded), label: 'Farmers'),
          NavigationDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments_rounded), label: 'Money'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month_rounded), label: 'Month'),
        ],
      ),
    );
  }
}
