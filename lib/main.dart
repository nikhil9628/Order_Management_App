import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'data/order_repository.dart';
import 'data/sync_queue_store.dart';
import 'providers/providers.dart';
import 'screens/order_list_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  final orderRepo = await HiveOrderRepository.open();
  final queueStore = await HiveSyncQueueStore.open();

  runApp(
    ProviderScope(
      overrides: [
        orderRepositoryProvider.overrideWithValue(orderRepo),
        syncQueueStoreProvider.overrideWithValue(queueStore),
      ],
      child: const OrderManagementApp(),
    ),
  );
}

class OrderManagementApp extends StatelessWidget {
  const OrderManagementApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Order Management',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1D4ED8),
        useMaterial3: true,
      ),
      home: const OrderListScreen(),
    );
  }
}
