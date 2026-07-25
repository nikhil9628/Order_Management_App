import 'order_item.dart';
import 'order_status.dart';

/// A single entry in an order's local audit trail. This is what the Order
/// Detail screen renders under "Activity" so the user can see exactly what
/// happened offline, when it synced, and whether a conflict occurred.
class OrderHistoryEntry {
  final DateTime timestamp;
  final String message;

  const OrderHistoryEntry({required this.timestamp, required this.message});

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'message': message,
      };

  factory OrderHistoryEntry.fromJson(Map<String, dynamic> json) =>
      OrderHistoryEntry(
        timestamp: DateTime.parse(json['timestamp'] as String),
        message: json['message'] as String,
      );
}

class Order {
  final String id;
  final String customerName;
  final String customerEmail;
  final List<OrderItem> items;
  final OrderStatus status;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Server-side version counter. Incremented every time the mock backend
  /// accepts a change. This is the basis for conflict detection: a client
  /// may only apply its queued change if the version it last saw still
  /// matches the server's current version.
  final int version;

  /// True while there is at least one queued-but-not-yet-synced change for
  /// this order. Drives the "pending sync" badge in the UI.
  final bool pendingSync;

  final List<OrderHistoryEntry> history;

  const Order({
    required this.id,
    required this.customerName,
    required this.customerEmail,
    required this.items,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    this.notes = '',
    this.pendingSync = false,
    this.history = const [],
  });

  double get total => items.fold(0.0, (sum, item) => sum + item.lineTotal);

  Order copyWith({
    String? customerName,
    String? customerEmail,
    List<OrderItem>? items,
    OrderStatus? status,
    String? notes,
    DateTime? updatedAt,
    int? version,
    bool? pendingSync,
    List<OrderHistoryEntry>? history,
  }) {
    return Order(
      id: id,
      customerName: customerName ?? this.customerName,
      customerEmail: customerEmail ?? this.customerEmail,
      items: items ?? this.items,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      pendingSync: pendingSync ?? this.pendingSync,
      history: history ?? this.history,
    );
  }

  Order withHistoryEntry(String message, {DateTime? at}) {
    return copyWith(
      history: [
        ...history,
        OrderHistoryEntry(timestamp: at ?? DateTime.now(), message: message),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerName': customerName,
        'customerEmail': customerEmail,
        'items': items.map((e) => e.toJson()).toList(),
        'status': status.name,
        'notes': notes,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'version': version,
        'pendingSync': pendingSync,
        'history': history.map((e) => e.toJson()).toList(),
      };

  factory Order.fromJson(Map<String, dynamic> json) => Order(
        id: json['id'] as String,
        customerName: json['customerName'] as String,
        customerEmail: json['customerEmail'] as String,
        items: (json['items'] as List)
            .map((e) => OrderItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        status: OrderStatus.fromName(json['status'] as String),
        notes: json['notes'] as String? ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        version: json['version'] as int,
        pendingSync: json['pendingSync'] as bool? ?? false,
        history: (json['history'] as List? ?? [])
            .map((e) => OrderHistoryEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
