import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:order_management_app/main.dart';

void main() {
  testWidgets('OrderManagementApp builds', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: OrderManagementApp(),
      ),
    );

    expect(find.byType(OrderManagementApp), findsOneWidget);
  });
}