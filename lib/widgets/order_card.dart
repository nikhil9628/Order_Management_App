import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/order.dart';
import 'status_badge.dart';

class OrderCard extends StatelessWidget {
  final Order order;
  final VoidCallback onTap;

  const OrderCard({super.key, required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        onTap: onTap,
        title: Row(
          children: [
            Expanded(
              child: Text(
                order.customerName,
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (order.pendingSync)
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(Icons.cloud_upload_outlined, size: 16, color: Colors.orange),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${order.id} · ${order.items.length} item(s) · '
            '${currency.format(order.total)}',
          ),
        ),
        trailing: StatusBadge(status: order.status),
      ),
    );
  }
}
