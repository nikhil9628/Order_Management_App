import '../models/order.dart';
import '../models/order_status.dart';

/// Outcome of trying to push a queued status change to the backend.
class PushResult {
  final bool success;
  final bool conflict;

  /// The server's current copy of the order — always returned, whether the
  /// push succeeded (reflects the new accepted state) or conflicted
  /// (reflects what changed underneath us).
  final Order serverOrder;

  const PushResult({
    required this.success,
    required this.conflict,
    required this.serverOrder,
  });
}

/// Thrown by [ApiClient] implementations to simulate a network failure
/// (timeout, no connection, 5xx, etc). The sync engine catches this and
/// leaves the operation queued for retry.
class ApiUnavailableException implements Exception {
  final String message;
  ApiUnavailableException([this.message = 'Network unavailable']);
  @override
  String toString() => 'ApiUnavailableException: $message';
}

/// Abstraction over "the backend". [MockApiService] is the real
/// implementation used by the app; tests use a small fake instead so sync
/// logic can be unit tested without any I/O.
abstract class ApiClient {
  Future<List<Order>> fetchOrders();

  Future<PushResult> pushStatusUpdate({
    required String orderId,
    required OrderStatus newStatus,
    required int baseVersion,
    String? note,
  });
}
