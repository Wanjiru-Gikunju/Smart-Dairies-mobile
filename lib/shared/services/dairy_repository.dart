import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/format.dart';
import 'api_client.dart';
import 'local_store.dart';

/// A calculated screen's data, and whether it is the last saved copy
/// (because the phone is offline).
class ViewResult<T> {
  const ViewResult(this.data, {this.stale = false, this.savedAt});

  final T data;
  final bool stale;
  final DateTime? savedAt;
}

class SyncProblem {
  const SyncProblem(this.table, this.id, this.message);

  final String table;
  final String id;
  final String message;
}

/// One place the screens read and write through.
///
/// Every entry is saved on the phone first and queued, then sent to the
/// server when there is internet. Screens rebuild when anything changes.
class DairyRepository extends ChangeNotifier {
  DairyRepository(this.store, this.api);

  final LocalStore store;
  final ApiClient api;
  final _uuid = const Uuid();

  bool syncing = false;
  bool offline = false;
  DateTime? lastSynced;
  final List<SyncProblem> problems = [];

  /// Goes up after every sync that reached the server, so calculated
  /// screens know to fetch again.
  int syncTick = 0;

  Timer? _debounce;
  Future<void>? _running;

  int get pending => store.outbox.length;

  // --- Reading -------------------------------------------------------------

  List<Map<String, dynamic>> rows(String table) => store.rows(table);

  Map<String, dynamic>? row(String table, String id) => store.row(table, id);

  // --- Writing -------------------------------------------------------------

  /// Saves a record (new when [id] is null) and returns its id.
  Future<String> save(String table, Map<String, dynamic> data, {String? id}) async {
    final recordId = id ?? _uuid.v4();
    final existing = store.row(table, recordId) ?? {};
    final record = {
      ...existing,
      ...data,
      'id': recordId,
      'deleted_at': null,
    };
    await store.records.put(LocalStore.key(table, recordId), record);
    final payload = Map<String, dynamic>.from(data)..remove('id');
    // Send the whole record as it stands, without server-only columns.
    final merged = {...existing, ...payload}
      ..remove('id')
      ..remove('created_at')
      ..remove('updated_at')
      ..remove('deleted_at');
    await store.outbox.put(LocalStore.key(table, recordId), {
      'table': table,
      'op': 'upsert',
      'id': recordId,
      'data': merged,
      '_v': _stamp(),
    });
    _changed();
    return recordId;
  }

  Future<void> delete(String table, String id) async {
    final existing = store.row(table, id);
    if (existing != null) {
      existing['deleted_at'] = DateTime.now().toUtc().toIso8601String();
      await store.records.put(LocalStore.key(table, id), existing);
    }
    await store.outbox.put(LocalStore.key(table, id), {'table': table, 'op': 'delete', 'id': id, '_v': _stamp()});
    _changed();
  }

  int _counter = 0;

  /// Marks each queued change, so a change queued while an older copy was
  /// being sent is not cleared by mistake.
  String _stamp() => '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';

  void _changed() {
    notifyListeners();
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => sync());
  }

  // --- Sync ----------------------------------------------------------------

  /// Sends what is waiting and fetches what changed. Safe to call often.
  Future<void> sync() {
    return _running ??= _sync().whenComplete(() => _running = null);
  }

  Future<void> _sync() async {
    syncing = true;
    notifyListeners();
    try {
      await _push();
      await _pull();
      offline = false;
      lastSynced = DateTime.now();
      syncTick++;
    } catch (error) {
      offline = isOffline(error);
      if (error is SignedOutException) rethrow;
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> _push() async {
    for (var round = 0; round < 20 && store.outbox.isNotEmpty; round++) {
      final keys = store.outbox.keys.take(500).toList();
      final stamps = <String, Object?>{};
      final changes = <Map<String, dynamic>>[];
      for (final k in keys) {
        final change = Map<String, dynamic>.from(store.outbox.get(k)!);
        stamps[k as String] = change.remove('_v');
        changes.add(change);
      }
      final response = await api.post('/sync/push', {'changes': changes});
      var fullPull = false;
      for (final result in (response['results'] as List)) {
        final table = result['table'] as String;
        final id = result['id'] as String;
        final key = LocalStore.key(table, id);
        // Only clear the outbox if nothing newer was queued meanwhile.
        final current = store.outbox.get(key);
        if (current != null && current['_v'] == stamps[key]) {
          await store.outbox.delete(key);
        }
        if (result['status'] == 'rejected') {
          problems.add(SyncProblem(table, id, result['error'] ?? 'Not saved'));
          await store.records.delete(key);
          fullPull = true;
        } else if (result['server_id'] != null) {
          // The server already had this slot under another id: keep theirs.
          final serverId = result['server_id'] as String;
          final local = store.row(table, id);
          await store.records.delete(key);
          if (local != null) {
            await store.records.put(LocalStore.key(table, serverId), {...local, 'id': serverId});
          }
        }
      }
      if (fullPull) await store.meta.delete('last_pull');
    }
  }

  Future<void> _pull() async {
    var more = true;
    while (more) {
      final since = store.meta.get('last_pull') as String?;
      final response = await api.get('/sync/pull', query: {'since': ?since});
      final changes = Map<String, dynamic>.from(response['changes'] as Map);
      for (final entry in changes.entries) {
        for (final raw in (entry.value as List)) {
          final row = Map<String, dynamic>.from(raw as Map);
          final key = LocalStore.key(entry.key, row['id'] as String);
          if (store.outbox.containsKey(key)) continue; // Margaret's newer change wins
          await store.records.put(key, row);
        }
      }
      await store.meta.put('last_pull', response['server_time'] as String);
      more = response['more'] == true;
    }
  }

  void clearProblems() {
    problems.clear();
    notifyListeners();
  }

  // --- Calculated screens (from the server, saved for offline) ------------

  Future<ViewResult<T>> view<T>(String path, {Map<String, dynamic>? query}) async {
    final cacheKey = '$path?${query ?? {}}';
    try {
      final data = await api.get(path, query: query);
      await store.cache.put(cacheKey, {'data': data, 'saved_at': DateTime.now().toIso8601String()});
      offline = false;
      return ViewResult<T>(data as T);
    } catch (error) {
      final saved = store.cache.get(cacheKey);
      if (saved != null && isOffline(error)) {
        offline = true;
        return ViewResult<T>(_deepCopy(saved['data']) as T,
            stale: true, savedAt: DateTime.tryParse(saved['saved_at'] ?? ''));
      }
      rethrow;
    }
  }

  Future<dynamic> post(String path, Object? body) => api.post(path, body);

  // --- Handy lookups for the screens --------------------------------------

  List<Map<String, dynamic>> branches() =>
      rows('branches')..sort((a, b) => (a['sort_order'] ?? 0).compareTo(b['sort_order'] ?? 0));

  List<Map<String, dynamic>> farmers({bool includeOwn = true, bool activeOnly = true}) {
    final list = rows('farmers').where((f) {
      if (!includeOwn && f['is_own_supply'] == true) return false;
      if (activeOnly && f['active'] == false) return false;
      return true;
    }).toList()
      ..sort((a, b) {
        final own = (b['is_own_supply'] == true ? 1 : 0) - (a['is_own_supply'] == true ? 1 : 0);
        if (own != 0) return own; // Gikunju first
        final order = (a['sort_order'] ?? 0).compareTo(b['sort_order'] ?? 0);
        return order != 0 ? order : (a['name'] as String).compareTo(b['name'] as String);
      });
    return list;
  }

  List<Map<String, dynamic>> onDay(String table, DateTime day, {String field = 'day'}) {
    final iso = isoDay(day);
    return rows(table).where((r) => r[field] == iso).toList();
  }

  Map<String, dynamic>? collection(String farmerId, DateTime day, String session) {
    final iso = isoDay(day);
    for (final r in rows('collections')) {
      if (r['farmer_id'] == farmerId && r['day'] == iso && r['session'] == session) return r;
    }
    return null;
  }

  Map<String, dynamic>? delivery(String branchId, DateTime day, String session) {
    final iso = isoDay(day);
    for (final r in rows('deliveries')) {
      if (r['branch_id'] == branchId && r['day'] == iso && r['session'] == session) return r;
    }
    return null;
  }

  Map<String, dynamic>? branchDay(String branchId, DateTime day) {
    final iso = isoDay(day);
    for (final r in rows('branch_days')) {
      if (r['branch_id'] == branchId && r['day'] == iso) return r;
    }
    return null;
  }

  double collected(DateTime day, {String? session}) => onDay('collections', day)
      .where((c) => session == null || c['session'] == session)
      .fold(0.0, (sum, c) => sum + numOf(c['litres']));

  double delivered(DateTime day, {String? session}) => onDay('deliveries', day)
      .where((d) => session == null || d['session'] == session)
      .fold(0.0, (sum, d) => sum + numOf(d['litres']));

  double homeUse(DateTime day) => onDay('home_use', day).fold(0.0, (s, h) => s + numOf(h['litres']));

  /// The farmer's rate in force on [day] (from the synced rates), if any.
  double? rateOn(String farmerId, DateTime day) {
    final iso = isoDay(day);
    final rates = rows('farmer_rates')
        .where((r) => r['farmer_id'] == farmerId && (r['effective_from'] as String).compareTo(iso) <= 0)
        .toList()
      ..sort((a, b) => (a['effective_from'] as String).compareTo(b['effective_from'] as String));
    return rates.isEmpty ? null : numOf(rates.last['rate_per_litre']);
  }

  double priceOn(String product, DateTime day) {
    final iso = isoDay(day);
    final prices = rows('prices')
        .where((p) => p['product'] == product && (p['effective_from'] as String).compareTo(iso) <= 0)
        .toList()
      ..sort((a, b) => (a['effective_from'] as String).compareTo(b['effective_from'] as String));
    if (prices.isNotEmpty) return numOf(prices.last['price_per_litre']);
    return product == 'mala' ? 80 : 70;
  }

  static dynamic _deepCopy(dynamic value) {
    if (value is Map) return {for (final e in value.entries) e.key.toString(): _deepCopy(e.value)};
    if (value is List) return [for (final v in value) _deepCopy(v)];
    return value;
  }
}
