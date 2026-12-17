import 'package:flutter/material.dart';
import 'package:flutter_example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('shows the connection form', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Pusher Client'), findsOneWidget);
    expect(find.text('Connection Settings'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Connect'), findsOneWidget);
    expect(find.text('DISCONNECTED'), findsOneWidget);
    expect(
      find.text('No logs yet. Connect to start receiving events.'),
      findsOneWidget,
    );
  });
}
