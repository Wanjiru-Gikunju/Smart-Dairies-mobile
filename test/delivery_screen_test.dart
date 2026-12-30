import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_dairies/core/utils/format.dart';
import 'package:smart_dairies/features/deliveries/screens/delivery_screen.dart';
import 'package:smart_dairies/shared/providers/providers.dart';
import 'package:smart_dairies/shared/services/api_client.dart';
import 'package:smart_dairies/shared/services/dairy_repository.dart';
import 'package:smart_dairies/shared/services/local_store.dart';

import 'repository_test.dart' show FakeServer, FakeTokens;

void main() {
  testWidgets('morning home use is taken off the milk suggested for Kahiga', (tester) async {
    late Directory dir;
    late DairyRepository repo;
    final day = dayOnly(DateTime.now());
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('smart_dairies_delivery');
      final store = await LocalStore.open(path: dir.path);
      for (final (id, name, order) in [('b1', 'Kahiga', 1), ('b2', 'Subukia Centre', 2), ('b3', 'Mathare', 3)]) {
        await store.records.put(LocalStore.key('branches', id), {'id': id, 'name': name, 'sort_order': order});
      }
      await store.records.put(LocalStore.key('collections', 'c1'),
          {'id': 'c1', 'farmer_id': 'f1', 'day': isoDay(day), 'session': 'morning', 'litres': '60'});
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = FakeServer();
      repo = DairyRepository(store, ApiClient(FakeTokens(), dio: dio));
    });

    // A tall screen, so every box on the page is built.
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWith((ref) => repo)],
      child: const MaterialApp(home: DeliveryScreen(session: 'morning')),
    ));
    await tester.pumpAndSettle();

    String box(int i) => tester.widgetList<TextField>(find.byType(TextField)).elementAt(i).controller!.text;
    // Boxes in order: home use litres, home use note, Kahiga, Subukia, Mathare.
    expect(box(2), '60');

    await tester.enterText(find.byType(TextField).first, '2');
    await tester.pump();
    expect(box(2), '58');
    expect(find.text('All shared out'), findsOneWidget);

    // Once Margaret types her own Kahiga figure, the app stops changing it.
    await tester.enterText(find.byType(TextField).at(2), '50');
    await tester.enterText(find.byType(TextField).first, '3');
    await tester.pump();
    expect(box(2), '50');
    expect(find.text('Still to share'), findsOneWidget);

    await tester.runAsync(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
  });
}
