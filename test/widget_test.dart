import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:monetra/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows the MONETRA dashboard without demo transactions', (tester) async {
    await tester.pumpWidget(const MonetraApp());
    await tester.pumpAndSettle();

    expect(find.text('MONETRA'), findsOneWidget);
    expect(find.text('RESUMEN DE ESTE MES'), findsOneWidget);
    expect(find.text('Aún no hay movimientos este mes.'), findsOneWidget);
  });
}
