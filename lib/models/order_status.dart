/// The lifecycle states of an order.
///
/// [priority] encodes how "advanced" a status is in the normal happy-path
/// flow. It is used by the conflict resolver: if two devices push different
/// statuses for the same order while offline, the more advanced status wins
/// (an order can't un-ship itself just because a stale client says
/// "processing"). `cancelled` is treated as maximally advanced because it's
/// terminal and safety-critical (we never want to silently un-cancel an
/// order a human explicitly cancelled).
enum OrderStatus {
  pending,
  processing,
  shipped,
  delivered,
  cancelled;

  static OrderStatus fromName(String name) {
    return OrderStatus.values.firstWhere(
      (s) => s.name == name,
      orElse: () => OrderStatus.pending,
    );
  }

  /// Higher = more "final"/advanced in the fulfillment lifecycle.
  int get priority {
    switch (this) {
      case OrderStatus.pending:
        return 0;
      case OrderStatus.processing:
        return 1;
      case OrderStatus.shipped:
        return 2;
      case OrderStatus.delivered:
        return 3;
      case OrderStatus.cancelled:
        return 4;
    }
  }

  String get label {
    switch (this) {
      case OrderStatus.pending:
        return 'Pending';
      case OrderStatus.processing:
        return 'Processing';
      case OrderStatus.shipped:
        return 'Shipped';
      case OrderStatus.delivered:
        return 'Delivered';
      case OrderStatus.cancelled:
        return 'Cancelled';
    }
  }

  /// Statuses a user is allowed to move *to* from the current status.
  /// Cancelled is reachable from anywhere except a terminal delivered/cancelled
  /// state; forward progress otherwise follows the happy path but we also
  /// allow skipping a step (e.g. pending -> shipped) since real warehouses
  /// sometimes batch-update.
  List<OrderStatus> get allowedNextStatuses {
    switch (this) {
      case OrderStatus.pending:
        return [
          OrderStatus.processing,
          OrderStatus.shipped,
          OrderStatus.cancelled,
        ];
      case OrderStatus.processing:
        return [OrderStatus.shipped, OrderStatus.cancelled];
      case OrderStatus.shipped:
        return [OrderStatus.delivered, OrderStatus.cancelled];
      case OrderStatus.delivered:
        return [];
      case OrderStatus.cancelled:
        return [];
    }
  }
}
