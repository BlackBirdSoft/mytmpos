import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/main.dart';

void main() {
  testWidgets('accueil affiche la marque et le logo officiels', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();

    expect(find.text('en toute simplicité.'), findsOneWidget);
    expect(find.byKey(const ValueKey('mytmpos-brand-logo')), findsOneWidget);
  });
}
