import 'package:flutter/widgets.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('accueil affiche la marque et le logo officiels', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();

    expect(find.text('en toute simplicité.'), findsOneWidget);
    expect(find.text('Commencer la configuration'), findsOneWidget);
    expect(find.byKey(const ValueKey('mytmpos-brand-logo')), findsOneWidget);
  });
}
