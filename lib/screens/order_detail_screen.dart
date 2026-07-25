import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/order.dart';
import '../providers/providers.dart';
import '../widgets/status_badge.dart';
import 'status_update_screen.dart';

class OrderDetailScreen extends ConsumerWidget {
  final String orderId;
  const OrderDetailScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ordersProvider);
    Order? maybeOrder;
    for (final o in state.orders) {
      if (o.id == orderId) {
        maybeOrder = o;
        break;
      }
    }

    if (maybeOrder == null) {
      return const Scaffold(body: Center(child: Text('Order not found')));
    }

    // Captured into a `final` so its non-null type survives into the
    // onPressed closure below — a non-final local's null-check doesn't
    // promote across closure boundaries.
    final order = maybeOrder;

    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('MMM d, h:mm a');

    return Scaffold(
      appBar: AppBar(title: Text(order.id), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                order.customerName,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              StatusBadge(status: order.status),
            ],
          ),
          Text(
            order.customerEmail,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (order.pendingSync)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: _PendingBanner(),
            ),
          const SizedBox(height: 20),
          Text('Items', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                for (final item in order.items)
                  ListTile(
                    dense: true,
                    title: Text(item.name),
                    subtitle: Text(
                      'Qty ${item.quantity} × ${currency.format(item.unitPrice)}',
                    ),
                    trailing: Text(currency.format(item.lineTotal)),
                  ),
                const Divider(height: 1),
                ListTile(
                  title: const Text(
                    'Total',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  trailing: Text(
                    currency.format(order.total),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Details', style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  dense: true,
                  title: const Text('Created'),
                  trailing: Text(dateFmt.format(order.createdAt)),
                ),
                ListTile(
                  dense: true,
                  title: const Text('Last updated'),
                  trailing: Text(dateFmt.format(order.updatedAt)),
                ),
                ListTile(
                  dense: true,
                  title: const Text('Server version'),
                  trailing: Text('v${order.version}'),
                ),
                if (order.notes.isNotEmpty)
                  ListTile(
                    dense: true,
                    title: const Text('Notes'),
                    subtitle: Text(order.notes),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (order.status.allowedNextStatuses.isNotEmpty)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.local_shipping_outlined),
                label: const Text('Update Status'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => StatusUpdateScreen(order: order),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 24),
          Text('Activity', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (order.history.isEmpty)
            const Text('No activity yet', style: TextStyle(color: Colors.grey))
          else
            Card(
              child: Column(
                children: [
                  for (final entry in order.history.reversed)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.circle, size: 8),
                      title: Text(entry.message),
                      subtitle: Text(dateFmt.format(entry.timestamp)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PendingBanner extends StatelessWidget {
  const _PendingBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: const Row(
        children: [
          Icon(Icons.cloud_upload_outlined, size: 14, color: Colors.deepOrange),
          SizedBox(width: 6),
          Text(
            'Pending sync',
            style: TextStyle(fontSize: 12, color: Colors.deepOrange),
          ),
        ],
      ),
    );
  }
}
