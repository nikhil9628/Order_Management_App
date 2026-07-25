import 'dart:math';

import '../models/order.dart';
import '../models/order_item.dart';
import '../models/order_status.dart';
import 'api_client.dart';

/// Stand-in backend. Holds "server truth" in memory, seeded with sample
/// orders on first use. Simulates:
///  - network latency (random 300-900ms)
///  - occasional transient failures (throws [ApiUnavailableException])
///  - version bump on every accepted write, for conflict detection
///
/// [simulateServerSideChange] lets the Settings screen deterministically
/// trigger a conflict for demo purposes: it changes an order "on the
/// server" out from under the client, as if another device/warehouse
/// terminal updated it.
class MockApiService implements ApiClient {
  final Random _random = Random();
  final Map<String, Order> _serverOrders = {};

  /// 0 disables simulated failures; tests set this via [failureRate].
  double failureRate;

  MockApiService({this.failureRate = 0.12}) {
    _seed();
  }

  void _seed() {
    final now = DateTime.now();
    final seedData = <Order>[
      Order(
        id: 'ord-1001',
        customerName: 'Ananya Rao',
        customerEmail: 'ananya.rao@example.com',
        items: const [
          OrderItem(id: 'i1', name: 'Wireless Mouse', quantity: 1, unitPrice: 799),
          OrderItem(id: 'i2', name: 'USB-C Hub', quantity: 2, unitPrice: 1299),
        ],
        status: OrderStatus.pending,
        createdAt: now.subtract(const Duration(hours: 5)),
        updatedAt: now.subtract(const Duration(hours: 5)),
        version: 1,
      ),
      Order(
        id: 'ord-1002',
        customerName: 'Vikram Singh',
        customerEmail: 'vikram.singh@example.com',
        items: const [
          OrderItem(id: 'i3', name: 'Mechanical Keyboard', quantity: 1, unitPrice: 4499),
        ],
        status: OrderStatus.processing,
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(hours: 2)),
        version: 2,
      ),
      Order(
        id: 'ord-1003',
        customerName: 'Meera Iyer',
        customerEmail: 'meera.iyer@example.com',
        items: const [
          OrderItem(id: 'i4', name: 'Monitor Stand', quantity: 1, unitPrice: 1899),
          OrderItem(id: 'i5', name: 'HDMI Cable', quantity: 3, unitPrice: 249),
        ],
        status: OrderStatus.shipped,
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(hours: 20)),
        version: 3,
      ),
      Order(
        id: 'ord-1004',
        customerName: 'Rahul Nair',
        customerEmail: 'rahul.nair@example.com',
        items: const [
          OrderItem(id: 'i6', name: 'Laptop Sleeve', quantity: 1, unitPrice: 999),
        ],
        status: OrderStatus.delivered,
        createdAt: now.subtract(const Duration(days: 4)),
        updatedAt: now.subtract(const Duration(days: 1)),
        version: 1,
      ),
      Order(
        id: 'ord-1005',
        customerName: 'Fatima Sheikh',
        customerEmail: 'fatima.sheikh@example.com',
        items: const [
          OrderItem(id: 'i7', name: 'Webcam 1080p', quantity: 1, unitPrice: 2199),
        ],
        status: OrderStatus.pending,
        createdAt: now.subtract(const Duration(hours: 1)),
        updatedAt: now.subtract(const Duration(hours: 1)),
        version: 1,
      ),
    ];
    for (final o in seedData) {
      _serverOrders[o.id] = o;
    }
  }

  Future<void> _latency() =>
      Future.delayed(Duration(milliseconds: 300 + _random.nextInt(600)));

  void _maybeFail() {
    if (_random.nextDouble() < failureRate) {
      throw ApiUnavailableException();
    }
  }

  @override
  Future<List<Order>> fetchOrders() async {
    await _latency();
    _maybeFail();
    return _serverOrders.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  @override
  Future<PushResult> pushStatusUpdate({
    required String orderId,
    required OrderStatus newStatus,
    required int baseVersion,
    String? note,
  }) async {
    await _latency();
    _maybeFail();

    final current = _serverOrders[orderId];
    if (current == null) {
      throw ApiUnavailableException('Order $orderId not found on server');
    }

    if (current.version != baseVersion) {
      // Something else changed the order since our client last saw it.
      return PushResult(success: false, conflict: true, serverOrder: current);
    }

    final updated = current.copyWith(
      status: newStatus,
      notes: note ?? current.notes,
      updatedAt: DateTime.now(),
      version: current.version + 1,
    );
    _serverOrders[orderId] = updated;
    return PushResult(success: true, conflict: false, serverOrder: updated);
  }

  /// Demo-only helper: simulates a *different* client (e.g. a warehouse
  /// terminal) changing this order's status directly on the server,
  /// bumping its version. Used by the Settings screen's "Simulate
  /// Server-Side Change" button to reliably produce a conflict for
  /// evaluators to observe.
  Future<Order> simulateServerSideChange(String orderId) async {
    await _latency();
    final current = _serverOrders[orderId];
    if (current == null) {
      throw ApiUnavailableException('Order $orderId not found on server');
    }
    final nextOptions = current.status.allowedNextStatuses;
    final next = nextOptions.isNotEmpty ? nextOptions.first : current.status;
    final updated = current.copyWith(
      status: next,
      updatedAt: DateTime.now(),
      version: current.version + 1,
    );
    _serverOrders[orderId] = updated;
    return updated;
  }
}
