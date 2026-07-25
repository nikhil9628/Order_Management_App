import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/providers.dart';
import '../widgets/order_card.dart';
import 'order_detail_screen.dart';
import 'settings_screen.dart';

class OrderListScreen extends ConsumerWidget {
  const OrderListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ordersProvider);
    final pendingCountAsync = ref.watch(pendingSyncCountProvider);
    final isOnline = ref.watch(connectivityServiceProvider).isOnline;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Orders'),
        centerTitle: true,
        actions: [
          _SyncIndicator(
            isSyncing: state.isSyncing,
            isOnline: isOnline,
            pendingCount: pendingCountAsync.asData?.value ?? 0,
            onTap: () => ref.read(ordersProvider.notifier).syncNow(),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!isOnline)
            Container(
              width: double.infinity,
              color: Colors.orange.shade50,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: const [
                  Icon(Icons.wifi_off, size: 16, color: Colors.deepOrange),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      "You're offline — changes will sync automatically once you're back online.",
                      style: TextStyle(fontSize: 12, color: Colors.deepOrange),
                    ),
                  ),
                ],
              ),
            ),
          if (state.lastSyncMessage != null)
            Container(
              width: double.infinity,
              color: Colors.blue.shade50,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                state.lastSyncMessage!,
                style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
              ),
            ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: OrderFilter.values.map((f) {
                final selected = f == state.filter;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: selected,
                    onSelected: (_) =>
                        ref.read(ordersProvider.notifier).setFilter(f),
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: state.isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: () =>
                        ref.read(ordersProvider.notifier).refreshFromServer(),
                    child: state.filteredOrders.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 120),
                              Center(child: Text('No orders in this filter')),
                            ],
                          )
                        : ListView.builder(
                            itemCount: state.filteredOrders.length,
                            itemBuilder: (context, index) {
                              final order = state.filteredOrders[index];
                              return OrderCard(
                                order: order,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        OrderDetailScreen(orderId: order.id),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SyncIndicator extends StatelessWidget {
  final bool isSyncing;
  final bool isOnline;
  final int pendingCount;
  final VoidCallback onTap;

  const _SyncIndicator({
    required this.isSyncing,
    required this.isOnline,
    required this.pendingCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: pendingCount > 0 ? '$pendingCount pending sync' : 'Synced',
      onPressed: onTap,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          isSyncing
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  isOnline
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_off_outlined,
                ),
          if (pendingCount > 0 && !isSyncing)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                child: Text(
                  '$pendingCount',
                  style: const TextStyle(color: Colors.white, fontSize: 9),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
