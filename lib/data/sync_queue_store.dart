import 'dart:convert';

import 'package:hive/hive.dart';

import '../models/sync_operation.dart';

/// Durable queue of not-yet-confirmed changes. Persisted so that if the app
/// is killed mid-offline-session, queued edits survive and get retried on
/// next launch instead of being silently lost.
abstract class SyncQueueStore {
  Future<List<SyncOperation>> getPendingOperations();
  Future<void> enqueue(SyncOperation op);
  Future<void> remove(String opId);
  Future<void> update(SyncOperation op);
  Future<void> clear();
}

class HiveSyncQueueStore implements SyncQueueStore {
  static const boxName = 'sync_queue_box';
  final Box<String> _box;

  HiveSyncQueueStore(this._box);

  static Future<HiveSyncQueueStore> open() async {
    final box = await Hive.openBox<String>(boxName);
    return HiveSyncQueueStore(box);
  }

  @override
  Future<List<SyncOperation>> getPendingOperations() async {
    final ops = _box.values
        .map((raw) => SyncOperation.fromJson(jsonDecode(raw) as Map<String, dynamic>))
        .toList();
    ops.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return ops;
  }

  @override
  Future<void> enqueue(SyncOperation op) async {
    await _box.put(op.id, jsonEncode(op.toJson()));
  }

  @override
  Future<void> remove(String opId) async {
    await _box.delete(opId);
  }

  @override
  Future<void> update(SyncOperation op) async {
    await _box.put(op.id, jsonEncode(op.toJson()));
  }

  @override
  Future<void> clear() async {
    await _box.clear();
  }
}

/// In-memory implementation used by unit tests.
class InMemorySyncQueueStore implements SyncQueueStore {
  final Map<String, SyncOperation> _store = {};

  @override
  Future<List<SyncOperation>> getPendingOperations() async {
    final ops = _store.values.toList();
    ops.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return ops;
  }

  @override
  Future<void> enqueue(SyncOperation op) async => _store[op.id] = op;

  @override
  Future<void> remove(String opId) async => _store.remove(opId);

  @override
  Future<void> update(SyncOperation op) async => _store[op.id] = op;

  @override
  Future<void> clear() async => _store.clear();
}
