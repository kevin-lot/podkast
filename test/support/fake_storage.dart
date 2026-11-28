/// An in-memory database, and a disk with a set free space.
library;

import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:podkast/src/db/database.dart';
import 'package:podkast/src/library/storage_space.dart';

/// A disk with [free] bytes left (100 GB unless set); null: unknown.
class FakeStorageSpace implements StorageSpace {
  FakeStorageSpace([this.free = 100 * 1000 * 1000 * 1000]);

  int? free;

  @override
  Future<int?> freeBytes(String path) async => free;
}

/// An in-memory database, as the app's.
AppDatabase memoryDatabase() => AppDatabase(
  // Streams closed synchronously: in widget tests, drift's close timer
  // would never fire on the fake clock, and tear-down would hang.
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);
