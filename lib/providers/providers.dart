import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../data/order_repository.dart';
import '../data/sync_queue_store.dart';
import '../models/order.dart';
import '../models/order_status.dart';
import '../services/api_client.dart';
import '../services/connectivity_service.dart';
import '../services/mock_api_service.dart';
import '../sync/sync_engine.dart';

/// These are overridden in main() once Hive boxes are opened, so the rest
/// of the app can depend on the abstract interfaces without caring whether
/// the concrete backing store is Hive (prod) or in-memory (tests/previews).
final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  throw UnimplementedError('orderRepositoryProvider must be overridden');
});

final syncQueueStoreProvider = Provider<SyncQueueStore>((ref) {
  throw UnimplementedError('syncQueueStoreProvider must be overridden');
});

final apiClientProvider = Provider<ApiClient>((ref) => MockApiService());

final connectivityServiceProvider = ChangeNotifierProvider<ConnectivityService>(
  (ref) => ConnectivityService(),
);

final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    orderRepository: ref.watch(orderRepositoryProvider),
    queueStore: ref.watch(syncQueueStoreProvider),
    apiClient: ref.watch(apiClientProvider),
  );
});

/// Number of operations currently waiting to sync. Rebuilt whenever
/// [OrdersNotifier] mutates the queue, via [pendingSyncRefreshProvider].
final pendingSyncCountProvider = FutureProvider<int>((ref) async {
  ref.watch(pendingSyncRefreshProvider);
  final ops = await ref.watch(syncQueueStoreProvider).getPendingOperations();
  return ops.length;
});

/// Bumped to force [pendingSyncCountProvider] to recompute after any
/// enqueue/sync cycle.
final pendingSyncRefreshProvider = StateProvider<int>((ref) => 0);

enum OrderFilter { all, pending, processing, shipped, delivered, cancelled }

extension OrderFilterX on OrderFilter {
  OrderStatus? get asStatus {
    switch (this) {
      case OrderFilter.all:
        return null;
      case OrderFilter.pending:
        return OrderStatus.pending;
      case OrderFilter.processing:
        return OrderStatus.processing;
      case OrderFilter.shipped:
        return OrderStatus.shipped;
      case OrderFilter.delivered:
        return OrderStatus.delivered;
      case OrderFilter.cancelled:
        return OrderStatus.cancelled;
    }
  }

  String get label {
    switch (this) {
      case OrderFilter.all:
        return 'All';
      case OrderFilter.pending:
        return 'Pending';
      case OrderFilter.processing:
        return 'Processing';
      case OrderFilter.shipped:
        return 'Shipped';
      case OrderFilter.delivered:
        return 'Delivered';
      case OrderFilter.cancelled:
        return 'Cancelled';
    }
  }
}

class OrdersState {
  final List<Order> orders;
  final OrderFilter filter;
  final bool isLoading;
  final bool isSyncing;
  final String? lastSyncMessage;

  const OrdersState({
    this.orders = const [],
    this.filter = OrderFilter.all,
    this.isLoading = false,
    this.isSyncing = false,
    this.lastSyncMessage,
  });

  List<Order> get filteredOrders {
    final status = filter.asStatus;
    if (status == null) return orders;
    return orders.where((o) => o.status == status).toList();
  }

  OrdersState copyWith({
    List<Order>? orders,
    OrderFilter? filter,
    bool? isLoading,
    bool? isSyncing,
    String? lastSyncMessage,
  }) {
    return OrdersState(
      orders: orders ?? this.orders,
      filter: filter ?? this.filter,
      isLoading: isLoading ?? this.isLoading,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncMessage: lastSyncMessage ?? this.lastSyncMessage,
    );
  }
}

/// Owns the order list end-to-end: initial load, filtering, optimistic
/// status updates, and triggering sync. This is the one StateNotifier the
/// UI screens talk to — they never touch the repository or sync engine
/// directly.
class OrdersNotifier extends StateNotifier<OrdersState> {
  final Ref ref;

  OrdersNotifier(this.ref) : super(const OrdersState());

  Future<void> loadInitial() async {
    state = state.copyWith(isLoading: true);
    final repo = ref.read(orderRepositoryProvider);
    final local = await repo.getAllOrders();
    local.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    state = state.copyWith(orders: local, isLoading: false);

    if (ref.read(connectivityServiceProvider).isOnline) {
      await refreshFromServer();
    }
  }

  Future<void> refreshFromServer() async {
    final engine = ref.read(syncEngineProvider);
    try {
      await engine.refreshFromServer();
      final repo = ref.read(orderRepositoryProvider);
      final local = await repo.getAllOrders();
      local.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      state = state.copyWith(orders: local);
    } catch (_) {
      // Offline or server hiccup during refresh — local cache still stands,
      // nothing to do. This is the essence of offline-first: failure to
      // reach the network is not an error state for the UI.
    }
  }

  void setFilter(OrderFilter filter) {
    state = state.copyWith(filter: filter);
  }

  Future<Order> updateStatus(Order order, OrderStatus newStatus, {String? note}) async {
    final engine = ref.read(syncEngineProvider);
    final updated = await engine.enqueueStatusUpdate(
      order: order,
      newStatus: newStatus,
      note: note,
    );
    _replaceOrderInState(updated);
    ref.read(pendingSyncRefreshProvider.notifier).state++;

    if (ref.read(connectivityServiceProvider).isOnline) {
      await syncNow();
    }
    return updated;
  }

  Future<void> syncNow() async {
    if (state.isSyncing) return;
    state = state.copyWith(isSyncing: true);
    final engine = ref.read(syncEngineProvider);
    final summary = await engine.processQueue();

    final repo = ref.read(orderRepositoryProvider);
    final local = await repo.getAllOrders();
    local.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    String message;
    if (!summary.hadActivity) {
      message = 'Nothing to sync';
    } else {
      final parts = <String>[];
      if (summary.succeeded > 0) parts.add('${summary.succeeded} synced');
      if (summary.conflicts > 0) parts.add('${summary.conflicts} conflict(s) resolved');
      if (summary.failed > 0) parts.add('${summary.failed} still offline');
      message = parts.join(', ');
    }

    state = state.copyWith(orders: local, isSyncing: false, lastSyncMessage: message);
    ref.read(pendingSyncRefreshProvider.notifier).state++;
  }

  void _replaceOrderInState(Order updated) {
    final list = [
      for (final o in state.orders)
        if (o.id == updated.id) updated else o,
    ];
    state = state.copyWith(orders: list);
  }

  Future<void> reloadOrder(String orderId) async {
    final repo = ref.read(orderRepositoryProvider);
    final fresh = await repo.getOrder(orderId);
    if (fresh != null) _replaceOrderInState(fresh);
  }
}

final ordersProvider = StateNotifierProvider<OrdersNotifier, OrdersState>((ref) {
  final notifier = OrdersNotifier(ref);
  notifier.loadInitial();

  // Whenever connectivity flips to online, try to flush the queue.
  ref.listen(connectivityServiceProvider, (previous, next) {
    if (next.isOnline && previous?.isOnline != true) {
      notifier.syncNow();
    }
  });

  return notifier;
});
