import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:salati_app/main.dart';

void main() {
  testWidgets('Salati app launches with all 3 Arabic navigation tabs', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SalatiApp());
    await tester.pump();

    expect(find.text('المواقيت'), findsOneWidget);
    expect(find.text('الأذكار والمسبحة'), findsOneWidget);
    expect(find.text('القبلة'), findsOneWidget);

    // التنقل إلى تبويب الأذكار والمسبحة ثم تبويب القبلة
    await tester.tap(find.text('الأذكار والمسبحة'));
    await tester.pump();
    expect(find.text('أذكار الصباح'), findsOneWidget);
    expect(find.text('أذكار المساء'), findsOneWidget);
    expect(find.text('المسبحة'), findsOneWidget);

    await tester.tap(find.text('القبلة'));
    await tester.pump();
    expect(find.text('اتجاه القبلة'), findsOneWidget);
  });
}
