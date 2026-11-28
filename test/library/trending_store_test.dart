import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/db/database.dart';
import 'package:podkast/src/library/trending_store.dart';

import '../support/fakes.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late FakeDirectory directory;
  var now = DateTime.utc(2026, 11, 26, 9);

  TrendingStore store() =>
      TrendingStore(db: db, directory: directory, clock: () => now);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    directory = FakeDirectory();
    now = DateTime.utc(2026, 11, 26, 9);
  });
  tearDown(() => db.close());

  test('nothing before the first fetch, then the list in order', () async {
    final trending = store();
    expect(await trending.watch().first, isNull);
    await trending.refresh();
    expect((await trending.watch().first)!.map((p) => p.title), [
      'Trending Show',
      'Dart Weekly',
    ]);
  });

  test('fetched again after an hour, or when forced', () async {
    final trending = store();
    await trending.refresh();
    now = now.add(const Duration(minutes: 59));
    await trending.refresh();
    expect(directory.trendingCalls, 1);
    await trending.refresh(force: true);
    expect(directory.trendingCalls, 2);
    now = now.add(const Duration(hours: 1));
    await trending.refresh();
    expect(directory.trendingCalls, 3);
  });

  test('offline: throws, and the stored list stays', () async {
    final trending = store();
    await trending.refresh();
    directory.offline = true;
    await expectLater(
      trending.refresh(force: true),
      throwsA(isA<SocketException>()),
    );
    expect(await trending.watch().first, hasLength(2));
  });
}
