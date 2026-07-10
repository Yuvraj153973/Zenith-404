import 'package:flutter_test/flutter_test.dart';
import 'package:hackathon_app/main.dart';

void main() {
  testWidgets('Zenith loads finance dashboard from JSON', (tester) async {
    await tester.pumpWidget(const ZenithApp());
    await tester.pumpAndSettle();

    expect(find.text('Zenith AI'), findsOneWidget);
    expect(find.text('Spending tracker'), findsOneWidget);
    expect(find.text('Scholarship matches'), findsOneWidget);
    expect(
      find.textContaining('Build your student money plan'),
      findsOneWidget,
    );
    expect(find.text('No expenses yet.'), findsOneWidget);
  });
}
