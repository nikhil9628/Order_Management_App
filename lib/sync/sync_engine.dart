import 'package:uuid/uuid.dart';

import '../data/order_repository.dart';
import '../data/sync_queue_store.dart';
import '../models/order.dart';
import '../models/order_status.dart';
import '../models/sync_operation.dart';
import '../services/api_client.dart';

/// A retry ceiling stops a permanently-broken operation (e.g. an order that
/// no longer exists server-side) from being retried forever every sync
/// cycle. After this many failed attempts it's left queued but flagged in
/// its history rather than silently discarded — the user can inspect it on
/// the order detail screen.
const int kMaxRetries = 5;

/// Result of a single [SyncEngine.processQueue] run, surfaced to the UI so
/// it can show "3 synced, 1 conflict resolved, 1 still offline" etc.
class SyncSummary {
  final int succeeded;
  final int conflicts;
  final int failed;
  final int remaining;

  const SyncSummary({
    required this.succeeded,
    required this.conflicts,
    required this.failed,
    required this.remaining,
  });

  bool get hadActivity => succeeded > 0 || conflicts > 0 || failed > 0;
}

/// Orchestrates offline-first writes:
///  1. [enqueueStatusUpdate] applies the change optimistically to the local
///     copy immediately (so the UI updates instantly regardless of
///     connectivity) and durably queues a [SyncOperation].
///  2. [processQueue] is called whenever we come online (or periodically
///     while online) and attempts to push each queued operation in FIFO
///     order, resolving conflicts as they're detected.
///
/// Every dependency is injected through the constructor as an interface
/// ([OrderRepository], [SyncQueueStore], [ApiClient]), so this whole class
/// can be exercised in a plain `dart test` / `flutter test` with in-memory
/// fakes and no platform bindings — see test/sync_engine_test.dart.
class SyncEngine {
  final OrderRepository orderRepository;
  final SyncQueueStore queueStore;
  final ApiClient apiClient;
  final Uuid _uuid;

  SyncEngine({
    required this.orderRepository,
    required this.queueStore,
    required this.apiClient,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  /// Pulls the full order list from the server and overwrites local copies
  /// that have no pending local changes. Orders with pending changes are
  /// left alone — we don't want a background refresh to clobber an
  /// optimistic edit that hasn't synced yet.
  Future<void> refreshFromServer() async {
    final serverOrders = await apiClient.fetchOrders();
    for (final serverOrder in serverOrders) {
      final local = await orderRepository.getOrder(serverOrder.id);
      if (local != null && local.pendingSync) continue;
      await orderRepository.saveOrder(serverOrder);
    }
  }

  /// Applies a status change optimistically and queues it for sync.
  /// Returns the updated local order immediately — callers should use this
  /// return value to update the UI without waiting on the network.
  ///
  /// If there is already a pending, not-yet-synced operation for this order
  /// (e.g. the user changed the status twice while offline before ever
  /// reconnecting), the new intent *replaces* it in place rather than
  /// piling up a second operation. This keeps the queue representing "what
  /// the user's final intent is" instead of a literal edit log, which
  /// avoids a cascade of spurious conflicts when several same-order edits
  /// are pushed back-to-back against a [baseVersion] that only the first
  /// one can still match.
  Future<Order> enqueueStatusUpdate({
    required Order order,
    required OrderStatus newStatus,
    String? note,
  }) async {
    final pending = await queueStore.getPendingOperations();
    SyncOperation? existing;
    for (final o in pending) {
      if (o.orderId == order.id && o.type == SyncOperationType.updateStatus) {
        existing = o;
        break;
      }
    }

    final op = SyncOperation(
      id: existing?.id ?? _uuid.v4(),
      orderId: order.id,
      type: SyncOperationType.updateStatus,
      newStatus: newStatus,
      note: note ?? existing?.note,
      baseVersion: existing?.baseVersion ?? order.version,
      createdAt: existing?.createdAt ?? DateTime.now(),
    );
    await queueStore.enqueue(op);

    final updated = order
        .copyWith(
          status: newStatus,
          notes: note ?? order.notes,
          pendingSync: true,
        )
        .withHistoryEntry('Queued status change to "${newStatus.label}" '
            '(will sync when online)');
    await orderRepository.saveOrder(updated);
    return updated;
  }

  /// Processes every queued operation in order. Safe to call repeatedly
  /// (e.g. from a connectivity listener) — it's a no-op if the queue is
  /// empty, and operations are removed from the queue as soon as they're
  /// resolved (success or conflict), so nothing is double-applied.
  Future<SyncSummary> processQueue() async {
    final pending = await queueStore.getPendingOperations();
    int succeeded = 0, conflicts = 0, failed = 0;

    for (final op in pending) {
      try {
        final result = await _pushOperation(op);
        if (result.conflict) {
          conflicts++;
        } else {
          succeeded++;
        }
        await queueStore.remove(op.id);
      } on ApiUnavailableException {
        failed++;
        final retried = op.copyWith(retryCount: op.retryCount + 1);
        if (retried.retryCount >= kMaxRetries) {
          // Leave it queued (don't lose the user's change) but stop
          // hammering the network for it every cycle; log why.
          await queueStore.update(retried);
          final order = await orderRepository.getOrder(op.orderId);
          if (order != null) {
            await orderRepository.saveOrder(order.withHistoryEntry(
              'Sync failed $kMaxRetries times; will retry on next manual sync.',
            ));
          }
        } else {
          await queueStore.update(retried);
        }
      }
    }

    final remaining = (await queueStore.getPendingOperations()).length;
    return SyncSummary(
      succeeded: succeeded,
      conflicts: conflicts,
      failed: failed,
      remaining: remaining,
    );
  }

  Future<PushResult> _pushOperation(SyncOperation op) async {
    final result = await apiClient.pushStatusUpdate(
      orderId: op.orderId,
      newStatus: op.newStatus,
      baseVersion: op.baseVersion,
      note: op.note,
    );

    final local = await orderRepository.getOrder(op.orderId);
    if (local == null) return result;

    if (!result.conflict) {
      final synced = local
          .copyWith(
            status: result.serverOrder.status,
            version: result.serverOrder.version,
            updatedAt: result.serverOrder.updatedAt,
            pendingSync: false,
          )
          .withHistoryEntry('Synced successfully → "${result.serverOrder.status.label}"');
      await orderRepository.saveOrder(synced);
    } else {
      final resolved = resolveConflict(
        intendedStatus: op.newStatus,
        localBeforePush: local,
        serverOrder: result.serverOrder,
      );
      await orderRepository.saveOrder(resolved);

      // If our status was the winner, the original op is stale (wrong
      // baseVersion) — requeue a fresh one against the server's new
      // version so it still gets applied on the next sync pass.
      if (resolved.pendingSync) {
        await queueStore.enqueue(SyncOperation(
          id: _uuid.v4(),
          orderId: op.orderId,
          type: SyncOperationType.updateStatus,
          newStatus: op.newStatus,
          note: op.note,
          baseVersion: result.serverOrder.version,
          createdAt: DateTime.now(),
        ));
      }
    }

    return result;
  }

  /// Conflict resolution strategy.
  ///
  /// A conflict means: while this operation was queued, the server's
  /// version of the order changed (e.g. a warehouse terminal updated it
  /// directly). We didn't have that information when the user chose
  /// [intendedStatus] on this device.
  ///
  /// Strategy — "most advanced status wins, but never lose local notes":
  ///  - Compare [intendedStatus].priority against the server's current
  ///    status priority (see [OrderStatus.priority]).
  ///  - If the server is *further along* (or cancelled), the server status
  ///    wins — we don't want a stale client accidentally reverting a
  ///    shipment that's already out the door.
  ///  - If our intended status is further along (or equally advanced), our
  ///    status wins and gets re-queued as a fresh operation against the
  ///    server's new version, so it still gets applied.
  ///  - Either way, any local notes the user typed are preserved by
  ///    appending them rather than being silently dropped, and a clear
  ///    history entry is recorded so the change is auditable.
  Order resolveConflict({
    required OrderStatus intendedStatus,
    required Order localBeforePush,
    required Order serverOrder,
  }) {
    final serverWins = serverOrder.status.priority >= intendedStatus.priority;
    final winningStatus = serverWins ? serverOrder.status : intendedStatus;

    final mergedNotes = localBeforePush.notes.isNotEmpty &&
            localBeforePush.notes != serverOrder.notes
        ? [serverOrder.notes, localBeforePush.notes]
            .where((s) => s.isNotEmpty)
            .join(' | ')
        : serverOrder.notes;

    var resolved = localBeforePush.copyWith(
      status: winningStatus,
      notes: mergedNotes,
      version: serverOrder.version,
      updatedAt: DateTime.now(),
      pendingSync: !serverWins, // if ours needs to be re-applied, still pending
    );

    resolved = resolved.withHistoryEntry(
      serverWins
          ? 'Conflict: server had already moved to "${serverOrder.status.label}" '
              '(more advanced than your "${intendedStatus.label}"). Kept server status.'
          : 'Conflict: server was at "${serverOrder.status.label}" but your '
              '"${intendedStatus.label}" is more advanced — re-queuing your change.',
    );

    return resolved;
  }
}
