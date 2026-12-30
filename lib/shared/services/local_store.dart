import 'package:hive_flutter/hive_flutter.dart';

/// Everything kept on the phone, in Hive (as in Lishe Poa):
///
/// * `records`: a copy of every synced row, keyed `table/id`.
/// * `outbox`: changes not yet sent to the server, keyed `table/id`, so a
///   record edited twice offline is sent once, as it stands now.
/// * `cache`: the last answer for each calculated screen, for use offline.
/// * `meta`: sync bookkeeping.
class LocalStore {
  LocalStore._(this.records, this.outbox, this.cache, this.meta);

  final Box<Map> records;
  final Box<Map> outbox;
  final Box<Map> cache;
  final Box meta;

  static Future<LocalStore> open({String? path}) async {
    if (path == null) {
      await Hive.initFlutter('smart_dairies');
    } else {
      Hive.init(path);
    }
    return LocalStore._(
      await Hive.openBox<Map>('records'),
      await Hive.openBox<Map>('outbox'),
      await Hive.openBox<Map>('cache'),
      await Hive.openBox('meta'),
    );
  }

  static String key(String table, String id) => '$table/$id';

  /// Live (not deleted) rows of one table.
  List<Map<String, dynamic>> rows(String table) {
    final prefix = '$table/';
    final out = <Map<String, dynamic>>[];
    for (final key in records.keys) {
      if (key is String && key.startsWith(prefix)) {
        final row = Map<String, dynamic>.from(records.get(key)!);
        if (row['deleted_at'] == null) out.add(row);
      }
    }
    return out;
  }

  Map<String, dynamic>? row(String table, String id) {
    final value = records.get(key(table, id));
    return value == null ? null : Map<String, dynamic>.from(value);
  }

  Future<void> clearAll() async {
    await records.clear();
    await outbox.clear();
    await cache.clear();
    await meta.clear();
  }
}
