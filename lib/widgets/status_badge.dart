import 'package:flutter/material.dart';

import '../models/order_status.dart';

Color colorForStatus(OrderStatus status) {
  switch (status) {
    case OrderStatus.pending:
      return const Color(0xFF8A6D00);
    case OrderStatus.processing:
      return const Color(0xFF1D4ED8);
    case OrderStatus.shipped:
      return const Color(0xFF7C3AED);
    case OrderStatus.delivered:
      return const Color(0xFF15803D);
    case OrderStatus.cancelled:
      return const Color(0xFFB91C1C);
  }
}

class StatusBadge extends StatelessWidget {
  final OrderStatus status;
  const StatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = colorForStatus(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}
