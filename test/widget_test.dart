import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/main.dart';

void main() {
  testWidgets('application affiche le nom MyTMPOS', (WidgetTester tester) async {
    await tester.pumpWidget(const MainApp());

    expect(find.text('MyTMPOS'), findsOneWidget);
  });
}
