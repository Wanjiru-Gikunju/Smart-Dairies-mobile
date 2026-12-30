import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_config.dart';
import 'core/theme/app_theme.dart';
import 'shared/providers/providers.dart';
import 'shared/routing/app_router.dart';
import 'shared/services/local_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await LocalStore.open();
  runApp(
    ProviderScope(
      overrides: [localStoreProvider.overrideWithValue(store)],
      child: const SmartDairiesApp(),
    ),
  );
}

class SmartDairiesApp extends ConsumerStatefulWidget {
  const SmartDairiesApp({super.key});

  @override
  ConsumerState<SmartDairiesApp> createState() => _SmartDairiesAppState();
}

class _SmartDairiesAppState extends ConsumerState<SmartDairiesApp> with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(AppConfig.syncInterval, (_) => _sync());
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Coming back to the app: jump to today and fetch what changed.
      ref.read(selectedDayProvider.notifier).state = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
      _sync();
    }
  }

  void _sync() {
    if (ref.read(authProvider).status == AuthStatus.signedIn) {
      ref.read(repositoryProvider).sync();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (previous, next) {
      if (next.status == AuthStatus.signedIn && previous?.status != AuthStatus.signedIn) _sync();
    });
    return MaterialApp.router(
      title: 'Smart Dairies',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
