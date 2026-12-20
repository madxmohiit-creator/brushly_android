import 'package:flutter_test/flutter_test.dart';
import 'package:brushly/main.dart';

void main() {
  testWidgets('BrushlyApp builds without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(const BrushlyApp());
    expect(find.byType(BrushlyApp), findsOneWidget);
  });
}
