import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order.dart';
import '../models/order_status.dart';
import '../providers/providers.dart';
import '../widgets/status_badge.dart';

class StatusUpdateScreen extends ConsumerStatefulWidget {
  final Order order;
  const StatusUpdateScreen({super.key, required this.order});

  @override
  ConsumerState<StatusUpdateScreen> createState() => _StatusUpdateScreenState();
}

class _StatusUpdateScreenState extends ConsumerState<StatusUpdateScreen> {
  OrderStatus? _selected;
  final _noteController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.order.status.allowedNextStatuses;
    final isOnline = ref.watch(connectivityServiceProvider).isOnline;

    return Scaffold(
      appBar: AppBar(title: const Text('Update Status')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Current: '),
                StatusBadge(status: widget.order.status),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'New status',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ...options.map(
              (status) => RadioListTile<OrderStatus>(
                value: status,
                groupValue: _selected,
                title: Text(status.label),
                onChanged: (v) => setState(() => _selected = v),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(),
                hintText: 'e.g. Left with building security',
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 20),
            if (!isOnline)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.wifi_off, size: 16, color: Colors.deepOrange),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "You're offline. This change will be saved now and "
                        "synced automatically when you're back online.",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.deepOrange,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _selected == null || _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Confirm'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    final wasOnline = ref.read(connectivityServiceProvider).isOnline;
    await ref
        .read(ordersProvider.notifier)
        .updateStatus(
          widget.order,
          _selected!,
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
        );
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          wasOnline
              ? 'Status updated and synced'
              : 'Status updated — queued for sync when back online',
        ),
      ),
    );
  }
}
