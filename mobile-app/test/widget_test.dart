import 'package:flutter_test/flutter_test.dart';
import 'package:saisa_mobile/main.dart';
import 'package:saisa_mobile/providers/auth_provider.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    final auth = AuthProvider();
    await tester.pumpWidget(SaisaApp(authProvider: auth));
    expect(find.byType(SaisaApp), findsOneWidget);
  });
}
