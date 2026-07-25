import 'order_status.dart';

enum SyncOperationType { updateStatus }

/// A single queued, not-yet-confirmed change made while offline (or made
/// online but not yet acknowledged by the server). Persisted so the queue
/// survives an app restart.
class SyncOperation {
  final String id;
  final String orderId;
  final SyncOperationType type;
  final OrderStatus newStatus;
  final String? note;

  /// The order [version] this operation was created against. Sent to the
  /// server so it can detect whether anything changed underneath us.
  final int baseVersion;

  final DateTime createdAt;
  final int retryCount;

  const SyncOperation({
    required this.id,
    required this.orderId,
    required this.type,
    required this.newStatus,
    required this.baseVersion,
    required this.createdAt,
    this.note,
    this.retryCount = 0,
  });

  SyncOperation copyWith({int? retryCount}) => SyncOperation(
        id: id,
        orderId: orderId,
        type: type,
        newStatus: newStatus,
        baseVersion: baseVersion,
        createdAt: createdAt,
        note: note,
        retryCount: retryCount ?? this.retryCount,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'orderId': orderId,
        'type': type.name,
        'newStatus': newStatus.name,
        'baseVersion': baseVersion,
        'createdAt': createdAt.toIso8601String(),
        'note': note,
        'retryCount': retryCount,
      };

  factory SyncOperation.fromJson(Map<String, dynamic> json) => SyncOperation(
        id: json['id'] as String,
        orderId: json['orderId'] as String,
        type: SyncOperationType.values
            .firstWhere((t) => t.name == json['type']),
        newStatus: OrderStatus.fromName(json['newStatus'] as String),
        baseVersion: json['baseVersion'] as int,
        createdAt: DateTime.parse(json['createdAt'] as String),
        note: json['note'] as String?,
        retryCount: json['retryCount'] as int? ?? 0,
      );
}
