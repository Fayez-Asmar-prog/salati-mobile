import 'package:flutter_test/flutter_test.dart';
import 'package:salati_app/main.dart';

void main() {
  testWidgets('Salati app launches smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SalatiApp());
  });
}
