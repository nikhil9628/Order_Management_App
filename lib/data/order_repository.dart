import 'dart:convert';

import 'package:hive/hive.dart';

import '../models/order.dart';

/// Local-first source of truth for orders. The UI always reads from here,
/// never directly from the network — the network only ever updates this
/// store (via the sync engine), which is what makes the app usable offline.
abstract class OrderRepository {
  Future<List<Order>> getAllOrders();
  Future<Order?> getOrder(String id);
  Future<void> saveOrder(Order order);
  Future<void> saveOrders(List<Order> orders);
  Future<void> clear();
}

/// Stores each order as a JSON string in a Hive box, keyed by order id.
/// JSON-in-a-box avoids needing generated Hive TypeAdapters/build_runner,
/// which keeps the project buildable without a code-gen step.
class HiveOrderRepository implements OrderRepository {
  static const boxName = 'orders_box';
  final Box<String> _box;

  HiveOrderRepository(this._box);

  static Future<HiveOrderRepository> open() async {
    final box = await Hive.openBox<String>(boxName);
    return HiveOrderRepository(box);
  }

  @override
  Future<List<Order>> getAllOrders() async {
    return _box.values
        .map((raw) => Order.fromJson(jsonDecode(raw) as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Order?> getOrder(String id) async {
    final raw = _box.get(id);
    if (raw == null) return null;
    return Order.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  @override
  Future<void> saveOrder(Order order) async {
    await _box.put(order.id, jsonEncode(order.toJson()));
  }

  @override
  Future<void> saveOrders(List<Order> orders) async {
    final map = {for (final o in orders) o.id: jsonEncode(o.toJson())};
    await _box.putAll(map);
  }

  @override
  Future<void> clear() async {
    await _box.clear();
  }
}

/// Pure in-memory implementation used by unit tests (see test/) so sync
/// logic can be exercised with zero Flutter/Hive bindings.
class InMemoryOrderRepository implements OrderRepository {
  final Map<String, Order> _store = {};

  @override
  Future<List<Order>> getAllOrders() async => _store.values.toList();

  @override
  Future<Order?> getOrder(String id) async => _store[id];

  @override
  Future<void> saveOrder(Order order) async => _store[order.id] = order;

  @override
  Future<void> saveOrders(List<Order> orders) async {
    for (final o in orders) {
      _store[o.id] = o;
    }
  }

  @override
  Future<void> clear() async => _store.clear();
}
