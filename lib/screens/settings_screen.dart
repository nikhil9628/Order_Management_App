import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectivity = ref.watch(connectivityServiceProvider);
    final pendingCountAsync = ref.watch(pendingSyncCountProvider);
    final ordersState = ref.watch(ordersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const _ProfileHeader(),
          const Divider(),
          const _SectionLabel('Connectivity'),
          SwitchListTile(
            title: const Text('Simulate Offline Mode'),
            subtitle: const Text('Force the app to behave as if there is no network, '
                'regardless of your actual connection.'),
            value: connectivity.manualOfflineOverride,
            onChanged: (value) => connectivity.setManualOfflineOverride(value),
          ),
          ListTile(
            leading: Icon(connectivity.isOnline ? Icons.cloud_done : Icons.cloud_off),
            title: Text(connectivity.isOnline ? 'Currently online' : 'Currently offline'),
          ),
          const Divider(),
          const _SectionLabel('Sync'),
          ListTile(
            leading: const Icon(Icons.pending_actions_outlined),
            title: const Text('Pending operations'),
            trailing: Text('${pendingCountAsync.asData?.value ?? 0}'),
          ),
          ListTile(
            leading: ordersState.isSyncing
                ? const SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync),
            title: const Text('Sync now'),
            onTap: ordersState.isSyncing
                ? null
                : () => ref.read(ordersProvider.notifier).syncNow(),
          ),
          if (ordersState.lastSyncMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Last result: ${ordersState.lastSyncMessage}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          const Divider(),
          const _SectionLabel('Conflict demo'),
          ListTile(
            leading: const Icon(Icons.science_outlined),
            title: const Text('Simulate server-side change'),
            subtitle: const Text(
                'Advances the first order\'s status directly on the mock server, '
                'as if another device updated it — queue a status change offline '
                'first, then trigger this, then sync to see conflict resolution.'),
            onTap: () => _simulateServerChange(context, ref),
          ),
          const Divider(),
          const _SectionLabel('Data'),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.red),
            title: const Text('Clear local data', style: TextStyle(color: Colors.red)),
            onTap: () => _confirmClear(context, ref),
          ),
          const SizedBox(height: 24),
          const Center(
            child: Padding(
              padding: EdgeInsets.only(bottom: 24),
              child: _AppCredit(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _simulateServerChange(BuildContext context, WidgetRef ref) async {
    final orders = ref.read(ordersProvider).orders;
    if (orders.isEmpty) return;
    final api = ref.read(apiClientProvider);
    // ignore: unnecessary_type_check
    final target = orders.first;
    try {
      // Direct cast since only MockApiService exposes this demo method.
      final result = await (api as dynamic).simulateServerSideChange(target.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Server moved ${target.id} to "${result.status.label}"')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not simulate server change')),
        );
      }
    }
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear local data?'),
        content: const Text('This removes all locally cached orders and any '
            'unsynced pending changes on this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear')),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(orderRepositoryProvider).clear();
      await ref.read(syncQueueStoreProvider).clear();
      await ref.read(ordersProvider.notifier).loadInitial();
      ref.read(pendingSyncRefreshProvider.notifier).state++;
    }
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Row(
        children: [
          CircleAvatar(radius: 28, child: Icon(Icons.person)),
          SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Warehouse Operator', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              Text('operator@digitalheroesco.com', style: TextStyle(color: Colors.grey)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey.shade600, letterSpacing: 0.5),
      ),
    );
  }
}

class _AppCredit extends StatelessWidget {
  const _AppCredit();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text('Order Management · v1.0.0', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
        const SizedBox(height: 4),
        Text(
          'Built for Digital Heroes Training Task',
          style: TextStyle(color: Colors.grey.shade500, fontSize: 12, decoration: TextDecoration.underline),
        ),
      ],
    );
  }
}
