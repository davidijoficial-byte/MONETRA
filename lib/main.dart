import 'package:flutter/material.dart';

void main() => runApp(const MonetraApp());

const bg = Color(0xFF0B0D12);
const panel = Color(0xFF151922);
const mint = Color(0xFF72E0B2);
const muted = Color(0xFF8C96A8);

class MonetraApp extends StatelessWidget {
  const MonetraApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MONETRA',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: bg,
          colorScheme: const ColorScheme.dark(primary: mint, surface: panel),
          useMaterial3: true,
        ),
        home: const HomeScreen(),
      );
}

class Movement {
  Movement(this.name, this.amount, this.date);
  final String name;
  final double amount;
  final DateTime date;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  double income = 1850;
  double savingsGoal = 300;
  final movements = <Movement>[
    Movement('MERCADONA', -24.90, DateTime.now()),
    Movement('REPSOL', -45, DateTime.now().subtract(const Duration(days: 1))),
    Movement('NÓMINA', 1850, DateTime.now().subtract(const Duration(days: 3))),
  ];

  double get expenses => movements.where((m) => m.amount < 0)
      .fold(0, (sum, m) => sum + m.amount.abs());
  double get available => income - expenses - savingsGoal;
  String money(double n) => n.toStringAsFixed(2).replaceAll('.', ',') + ' €';

  Future<void> addMovement() async {
    final name = TextEditingController();
    final amount = TextEditingController();
    final result = await showDialog<Movement>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Añadir movimiento'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Establecimiento o concepto')),
          TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(labelText: 'Importe (€)', hintText: '-24,90 o 1500')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            final parsed = double.tryParse(amount.text.replaceAll(',', '.'));
            if (name.text.trim().isNotEmpty && parsed != null && parsed != 0) {
              Navigator.pop(context, Movement(name.text.trim().toUpperCase(), parsed, DateTime.now()));
            }
          }, child: const Text('Guardar')),
        ],
      ),
    );
    name.dispose();
    amount.dispose();
    if (result != null) setState(() {
      movements.insert(0, result);
      if (result.amount > 0) income += result.amount;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(child: IndexedStack(index: tab, children: [overview(), history(), savings()])),
        floatingActionButton: tab == 1 ? FloatingActionButton(
          onPressed: addMovement, backgroundColor: mint, foregroundColor: bg,
          child: const Icon(Icons.add)) : null,
        bottomNavigationBar: NavigationBar(
          backgroundColor: panel, indicatorColor: mint.withValues(alpha: .15),
          selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'Inicio'),
            NavigationDestination(icon: Icon(Icons.receipt_long_rounded), label: 'Movimientos'),
            NavigationDestination(icon: Icon(Icons.savings_outlined), label: 'Ahorro'),
          ],
        ),
      );

  Widget overview() => ListView(padding: const EdgeInsets.all(20), children: [
    Row(children: [
      Container(width: 44, height: 44, decoration: BoxDecoration(color: mint.withValues(alpha: .14), borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.account_balance_wallet_rounded, color: mint)),
      const SizedBox(width: 12),
      const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('MONETRA', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 2)),
        Text('PERSONAL FINANCE · SMART SAVINGS', style: TextStyle(fontSize: 8, color: muted, letterSpacing: 1)),
      ]),
      const Spacer(), const Icon(Icons.notifications_none_rounded, color: muted),
    ]),
    const SizedBox(height: 30),
    const Text('TU RESUMEN', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 2)),
    const SizedBox(height: 12),
    Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFF1D3A35), Color(0xFF17252A)]),
      borderRadius: BorderRadius.circular(24), border: Border.all(color: mint.withValues(alpha: .2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('DINERO DISPONIBLE', style: TextStyle(color: Color(0xFFB8D7CC), fontSize: 11, letterSpacing: 1.5)),
        const SizedBox(height: 8),
        Text(money(available), style: const TextStyle(fontSize: 35, fontWeight: FontWeight.w800)),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(child: metric('INGRESOS', money(income))),
          Expanded(child: metric('GASTOS', money(expenses))),
        ]),
      ]),
    ),
    const SizedBox(height: 25),
    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      const Text('Movimientos recientes', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      TextButton(onPressed: () => setState(() => tab = 1), child: const Text('Ver todos')),
    ]),
    ...movements.take(3).map(movementTile),
    const SizedBox(height: 14), goalCard(),
  ]);

  Widget metric(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: const TextStyle(color: Color(0xFFB8D7CC), fontSize: 9, letterSpacing: 1)),
    const SizedBox(height: 4), Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
  ]);

  Widget movementTile(Movement m) {
    final positive = m.amount > 0;
    final date = m.date.day.toString().padLeft(2, '0') + '/' +
        m.date.month.toString().padLeft(2, '0') + '/' + m.date.year.toString();
    return Container(margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFF1D2330), borderRadius: BorderRadius.circular(13)),
          child: Icon(positive ? Icons.south_west_rounded : Icons.north_east_rounded, color: positive ? mint : const Color(0xFFE6A18E))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          Text(date, style: const TextStyle(color: muted, fontSize: 11)),
        ])),
        Text((positive ? '+' : '−') + money(m.amount.abs()),
          style: TextStyle(fontWeight: FontWeight.w700, color: positive ? mint : Colors.white)),
      ]),
    );
  }

  Widget goalCard() => Container(padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('OBJETIVO DE AHORRO', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.5)),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        const Text('Meta mensual'), Text(money(savingsGoal), style: const TextStyle(color: mint, fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 12),
      ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(
        value: (expenses / (income == 0 ? 1 : income)).clamp(0, 1), minHeight: 7,
        backgroundColor: const Color(0xFF252C39), color: mint)),
      const SizedBox(height: 8),
      const Text('Controla tus gastos y mantén tu objetivo a la vista.', style: TextStyle(color: muted, fontSize: 11)),
    ]),
  );

  Widget history() => ListView(padding: const EdgeInsets.all(20), children: [
    const Text('Movimientos', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800)),
    const SizedBox(height: 5),
    const Text('Todos tus ingresos y gastos, en un solo lugar.', style: TextStyle(color: muted)),
    const SizedBox(height: 24),
    Text('HISTORIAL · ' + movements.length.toString() + ' MOVIMIENTOS',
      style: const TextStyle(color: muted, fontSize: 10, letterSpacing: 1.5)),
    const SizedBox(height: 12), ...movements.map(movementTile),
  ]);

  Widget savings() => ListView(padding: const EdgeInsets.all(20), children: [
    const Text('Ahorro', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800)),
    const SizedBox(height: 6),
    const Text('Tu objetivo, siempre bajo control.', style: TextStyle(color: muted)),
    const SizedBox(height: 24),
    Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('OBJETIVO MENSUAL', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.5)),
        const SizedBox(height: 10), Text(money(savingsGoal), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10), const Text('Ajusta tu objetivo de ahorro.', style: TextStyle(color: muted, fontSize: 12)),
        Slider(value: savingsGoal, min: 0, max: 1500, divisions: 60,
          onChanged: (v) => setState(() => savingsGoal = v)),
      ]),
    ),
    const SizedBox(height: 18),
    Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('INGRESOS MENSUALES', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.5)),
        const SizedBox(height: 8), Text(money(income), style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700)),
        TextButton(onPressed: editIncome, child: const Text('Editar ingresos')),
      ]),
    ),
  ]);

  Future<void> editIncome() async {
    final c = TextEditingController(text: income.toStringAsFixed(2));
    final value = await showDialog<double>(context: context, builder: (context) => AlertDialog(
      backgroundColor: panel, title: const Text('Ingresos mensuales'),
      content: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(suffixText: '€')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(context, double.tryParse(c.text.replaceAll(',', '.'))),
          child: const Text('Guardar')),
      ],
    ));
    c.dispose();
    if (value != null && value >= 0) setState(() => income = value);
  }
}
