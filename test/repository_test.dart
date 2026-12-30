import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_dairies/features/today/screens/today_screen.dart';
import 'package:smart_dairies/shared/services/api_client.dart';
import 'package:smart_dairies/shared/services/dairy_repository.dart';
import 'package:smart_dairies/shared/services/local_store.dart';
import 'package:smart_dairies/shared/services/token_storage.dart';

class FakeTokens extends TokenStorage {
  @override
  Future<String?> accessToken() async => 'token';
  @override
  Future<String?> refreshToken() async => 'refresh';
  @override
  Future<String?> userName() async => 'Margaret';
}

/// Answers like the backend: push saves everything (one record is matched to
/// an existing server id), pull returns one branch.
class FakeServer implements HttpClientAdapter {
  final pushed = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object body;
    if (options.path == '/sync/push') {
      final changes = (options.data['changes'] as List).cast<Map<String, dynamic>>();
      pushed.addAll(changes);
      body = {
        'results': [
          for (final c in changes)
            {
              'table': c['table'],
              'id': c['id'],
              'status': 'saved',
              'server_id': c['table'] == 'deliveries' ? 'server-delivery' : null,
            },
        ],
        'server_time': '2026-06-01T10:00:00Z',
      };
    } else if (options.path == '/sync/pull') {
      body = {
        'changes': {
          'branches': [
            {'id': 'b1', 'name': 'Kahiga', 'sort_order': 1, 'deleted_at': null},
          ],
        },
        'server_time': '2026-06-01T10:00:00Z',
        'more': false,
      };
    } else {
      return ResponseBody.fromString('{}', 404, headers: _json);
    }
    return ResponseBody.fromString(jsonEncode(body), 200, headers: _json);
  }

  static const _json = {
    Headers.contentTypeHeader: ['application/json'],
  };

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  late LocalStore store;
  late FakeServer server;
  late DairyRepository repo;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('smart_dairies_test');
    store = await LocalStore.open(path: dir.path);
    server = FakeServer();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
    repo = DairyRepository(store, ApiClient(FakeTokens(), dio: dio));
  });

  tearDown(() async {
    repo.dispose();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('saving works offline first, then sync empties the outbox', () async {
    final id = await repo.save('collections', {'farmer_id': 'f1', 'day': '2026-06-01', 'session': 'morning', 'litres': '12.5'});
    expect(repo.row('collections', id)?['litres'], '12.5');
    expect(repo.pending, 1);

    await repo.sync();

    expect(repo.pending, 0);
    expect(server.pushed.single['data'], isNot(contains('id')));
    expect(server.pushed.single.containsKey('_v'), isFalse);
    expect(repo.branches().single['name'], 'Kahiga');
  });

  test('an edit sends the whole record once', () async {
    final id = await repo.save('collections', {'farmer_id': 'f1', 'day': '2026-06-01', 'session': 'morning', 'litres': '10'});
    await repo.save('collections', {'litres': '11'}, id: id);
    expect(repo.pending, 1);
    await repo.sync();
    final data = server.pushed.single['data'] as Map;
    expect(data['litres'], '11');
    expect(data['farmer_id'], 'f1');
  });

  test('a record the server already had takes the server id', () async {
    await repo.save('deliveries', {'branch_id': 'b1', 'day': '2026-06-01', 'session': 'morning', 'litres': '60'});
    await repo.sync();
    final rows = repo.rows('deliveries');
    expect(rows.single['id'], 'server-delivery');
  });

  test('the day path ticks green from what is on the phone', () async {
    final day = DateTime(2026, 6, 1);
    expect(buildSteps(repo, day).first.done, isFalse);
    await repo.save('collections', {'farmer_id': 'f1', 'day': '2026-06-01', 'session': 'morning', 'litres': '5'});
    expect(buildSteps(repo, day).first.done, isTrue);
  });
}
