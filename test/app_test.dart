import 'package:flutter_test/flutter_test.dart';
import 'package:dual_phone_console/main.dart';

void main() {
  testWidgets('shows the display and controller role picker', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const DualPhoneConsoleApp());

    expect(find.text('DUAL PHONE CONSOLE'), findsOneWidget);
    expect(find.text('DISPLAY'), findsWidgets);
    expect(find.text('CONTROLLER'), findsWidgets);
    expect(find.text('iPhone 15 Pro Max'), findsOneWidget);
    expect(find.text('Galaxy S10 5G'), findsOneWidget);
  });
}
