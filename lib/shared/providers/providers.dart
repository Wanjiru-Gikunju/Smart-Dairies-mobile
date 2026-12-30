import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/format.dart';
import '../services/api_client.dart';
import '../services/dairy_repository.dart';
import '../services/local_store.dart';
import '../services/token_storage.dart';

/// Opened in main() before the app starts, then passed in as an override.
final localStoreProvider = Provider<LocalStore>((ref) => throw UnimplementedError('Open LocalStore in main()'));

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(ref.watch(tokenStorageProvider));
  client.onSignedOut = () => ref.read(authProvider.notifier).signedOut();
  return client;
});

final repositoryProvider = ChangeNotifierProvider<DairyRepository>(
  (ref) => DairyRepository(ref.watch(localStoreProvider), ref.watch(apiClientProvider)),
);

// --- Sign-in -----------------------------------------------------------------

enum AuthStatus { checking, signedOut, signedIn }

class AuthState {
  const AuthState(this.status, {this.name});

  final AuthStatus status;
  final String? name;
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._ref) : super(const AuthState(AuthStatus.checking)) {
    _check();
  }

  final Ref _ref;

  Future<void> _check() async {
    final tokens = _ref.read(tokenStorageProvider);
    final token = await tokens.refreshToken();
    state = token == null
        ? const AuthState(AuthStatus.signedOut)
        : AuthState(AuthStatus.signedIn, name: await tokens.userName());
  }

  Future<void> signIn(String phone, String pin) async {
    final user = await _ref.read(apiClientProvider).login(phone, pin);
    state = AuthState(AuthStatus.signedIn, name: user['name'] as String?);
    _ref.read(repositoryProvider).sync();
  }

  Future<void> signOut() async {
    await _ref.read(apiClientProvider).logout();
    state = const AuthState(AuthStatus.signedOut);
  }

  void signedOut() {
    if (state.status == AuthStatus.signedIn) {
      _ref.read(tokenStorageProvider).clear();
      state = const AuthState(AuthStatus.signedOut);
    }
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) => AuthNotifier(ref));

// --- The day Margaret is working on -----------------------------------------------

final selectedDayProvider = StateProvider<DateTime>((ref) => dayOnly(DateTime.now()));

// --- Calculated screens (refetched after every sync) ----------------------------

int _tick(Ref ref) => ref.watch(repositoryProvider.select((r) => r.syncTick));

final todayViewProvider = FutureProvider.autoDispose.family<ViewResult<Map<String, dynamic>>, String>((ref, day) {
  _tick(ref);
  return ref.read(repositoryProvider).view<Map<String, dynamic>>('/today', query: {'day': day});
});

/// Key: "year-month".
final statementsProvider = FutureProvider.autoDispose.family<ViewResult<List<dynamic>>, String>((ref, ym) {
  _tick(ref);
  final parts = ym.split('-');
  return ref.read(repositoryProvider).view<List<dynamic>>('/months/${parts[0]}/${parts[1]}/statements');
});

/// Key: "farmerId|year|month".
final statementProvider = FutureProvider.autoDispose.family<ViewResult<Map<String, dynamic>>, String>((ref, key) {
  _tick(ref);
  final parts = key.split('|');
  return ref.read(repositoryProvider).view<Map<String, dynamic>>(
    '/farmers/${parts[0]}/statement',
    query: {'year': parts[1], 'month': parts[2]},
  );
});

/// Key: "year-month".
final reportProvider = FutureProvider.autoDispose.family<ViewResult<Map<String, dynamic>>, String>((ref, ym) {
  _tick(ref);
  final parts = ym.split('-');
  return ref.read(repositoryProvider).view<Map<String, dynamic>>('/months/${parts[0]}/${parts[1]}/report');
});

/// Key: "year-month".
final ratesProvider = FutureProvider.autoDispose.family<ViewResult<List<dynamic>>, String>((ref, ym) {
  _tick(ref);
  final parts = ym.split('-');
  return ref.read(repositoryProvider).view<List<dynamic>>('/months/${parts[0]}/${parts[1]}/rates');
});

/// Key: "branchId|startDay|endDay".
final ledgerProvider = FutureProvider.autoDispose.family<ViewResult<Map<String, dynamic>>, String>((ref, key) {
  _tick(ref);
  final parts = key.split('|');
  return ref.read(repositoryProvider).view<Map<String, dynamic>>(
    '/branches/${parts[0]}/ledger',
    query: {'start': parts[1], 'end': parts[2]},
  );
});
