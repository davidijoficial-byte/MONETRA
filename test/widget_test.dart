import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:monetra/main.dart';
import 'package:monetra/sms_parser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('movement data can be serialized and restored', () {
    final original = Movement(
      id: 'test-1',
      name: 'MERCADONA',
      amount: -12.50,
      date: DateTime(2026, 12, 8, 14, 30),
      source: 'Aviso bancario',
      pendingConfirmation: true,
      raw: 'Compra en MERCADONA 12,50 EUR',
    );

    final restored = Movement.fromJson(original.toJson());

    expect(restored.id, original.id);
    expect(restored.name, original.name);
    expect(restored.amount, original.amount);
    expect(restored.date, original.date);
    expect(restored.source, original.source);
    expect(restored.raw, original.raw);
    expect(restored.pendingConfirmation, isTrue);
  });

  testWidgets('dashboard starts without fabricated transactions', (tester) async {
    await tester.pumpWidget(const MonetraApp());
    await tester.pumpAndSettle();

    expect(find.text('MONETRA'), findsOneWidget);
    expect(find.text('RESUMEN DE ESTE MES'), findsOneWidget);
    expect(find.text('Aún no hay movimientos este mes.'), findsOneWidget);
  });
}

  test('parses Caja Rural purchase confirmation without retaining its code', () {
    const sms = 'INFO: Para confirmar tu compra en BK 21814-CORIA por 48,40 EUR, con tu tarjeta ****5611, introduce este codigo 365116';
    final parsed = BankSmsParser.parse(sms);
    final safeText = BankSmsParser.sanitize(sms);

    expect(parsed.merchant, 'BK 21814-CORIA');
    expect(parsed.amount, 48.40);
    expect(parsed.isIncome, isFalse);
    expect(parsed.pendingConfirmation, isTrue);
    expect(safeText.contains('365116'), isFalse);
    expect(safeText.contains('[OCULTO]'), isTrue);
  });
