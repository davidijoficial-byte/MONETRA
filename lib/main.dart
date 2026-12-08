import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:app_links/app_links.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sms_parser.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MonetraApp());
}

const bg = Color(0xFF0B0D12);
const panel = Color(0xFF151922);
const mint = Color(0xFF72E0B2);
const muted = Color(0xFF8C96A8);

class Movement {
  Movement({required this.id, required this.name, required this.amount, required this.date, this.source = 'Manual', this.raw, this.pendingConfirmation = false});
  final String id, name, source;
  final double amount;
  final DateTime date;
  final String? raw;
  final bool pendingConfirmation;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'amount': amount, 'date': date.toIso8601String(), 'source': source, 'raw': raw, 'pendingConfirmation': pendingConfirmation};
  factory Movement.fromJson(Map<String, dynamic> j) => Movement(
    id: j['id'] as String, name: j['name'] as String, amount: (j['amount'] as num).toDouble(),
    date: DateTime.parse(j['date'] as String), source: (j['source'] as String?) ?? 'Manual', raw: j['raw'] as String?, pendingConfirmation: j['pendingConfirmation'] as bool? ?? false);
}

class MonetraApp extends StatelessWidget {
  const MonetraApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MONETRA', debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: mint, surface: panel), useMaterial3: true),
    home: const HomeScreen());
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _dataKey = 'monetra_movements_v1', _goalKey = 'monetra_goal_v1';
  List<Movement> movements = [];
  int tab = 0;
  double goal = 300;
  bool loading = true;
  late final AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  String? _queuedIncomingText;

  @override
  void initState() {
    super.initState();
    _appLinks = AppLinks();
    _linkSubscription = _appLinks.uriLinkStream.listen(
      _handleIncomingUri,
      onError: (Object _) {},
    );
    _load().then((_) async {
      final queued = _queuedIncomingText;
      _queuedIncomingText = null;
      if (queued != null) await _importRuralviaNotification(queued);
      await _readInitialLink();
    });
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  Future<void> _readInitialLink() async {
    try {
      final uri = await _appLinks.getInitialLink();
      if (uri != null) await _handleIncomingUri(uri);
    } catch (_) {
      _toast('No se pudo abrir el aviso recibido desde Atajos.');
    }
  }

  Future<void> _handleIncomingUri(Uri uri) async {
    final isImportLink = uri.scheme == 'monetra' &&
        (uri.host == 'import' || uri.path == '/import');
    if (!isImportLink) return;
    final text = uri.queryParameters['text']?.trim();
    if (text == null || text.isEmpty) {
      _toast('El enlace de Atajos no contiene el texto de la notificación.');
      return;
    }
    if (loading) {
      _queuedIncomingText = text;
      return;
    }
    await _importRuralviaNotification(text);
  }

  Future<void> _importRuralviaNotification(String notificationText) async {
    final safeText = BankSmsParser.sanitize(notificationText);
    final now = DateTime.now();
    if (movements.any((m) =>
        m.source == 'Ruralvía' &&
        m.raw == safeText &&
        now.difference(m.date).inSeconds.abs() <= 120)) {
      _toast('Esta notificación de Ruralvía ya está registrada.');
      return;
    }

    final parsed = BankSmsParser.parse(notificationText);
    if (parsed.amount == null || parsed.merchant.isEmpty) {
      _toast('He recibido el aviso, pero necesito revisar su formato para extraer bien el comercio y el importe.');
      await _edit(sms: notificationText);
      return;
    }

    final movement = Movement(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: parsed.merchant.toUpperCase(),
      amount: parsed.isIncome ? parsed.amount! : -parsed.amount!,
      date: now,
      source: 'Ruralvía',
      raw: safeText,
      pendingConfirmation: false,
    );
    setState(() {
      movements.add(movement);
      movements.sort((a, b) => b.date.compareTo(a.date));
    });
    await _save();
    _toast('Movimiento de Ruralvía registrado.');
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_dataKey);
      final list = raw == null ? <Movement>[] : (jsonDecode(raw) as List)
        .map((e) => Movement.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      list.sort((a,b) => b.date.compareTo(a.date));
      if (!mounted) return;
      setState(() { movements = list; goal = p.getDouble(_goalKey) ?? 300; loading = false; });
    } catch (_) {
      if (mounted) setState(() => loading = false);
      _toast('No se pudieron cargar los datos guardados.');
    }
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_dataKey, jsonEncode(movements.map((e) => e.toJson()).toList()));
    await p.setDouble(_goalKey, goal);
  }

  bool _thisMonth(DateTime d) { final n = DateTime.now(); return d.year == n.year && d.month == n.month; }
  List<Movement> get thisMonth => movements.where((m) => _thisMonth(m.date)).toList();
  double get income => thisMonth.where((m) => !m.pendingConfirmation && m.amount > 0).fold(0, (s,m) => s + m.amount);
  double get expenses => thisMonth.where((m) => !m.pendingConfirmation && m.amount < 0).fold(0, (s,m) => s + m.amount.abs());
  double get available => income - expenses - goal;
  String money(double v) => v.toStringAsFixed(2).replaceAll('.', ',') + ' €';
  String dateText(DateTime d) => '${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year}';
  void _toast(String s) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s))); }

  Future<void> _edit({Movement? old, String? sms}) async {
    final parsedSms = sms == null ? null : BankSmsParser.parse(sms);
    final name = TextEditingController(text: old?.name ?? parsedSms?.merchant ?? '');
    final amount = TextEditingController(text: old == null ? (parsedSms?.amount?.toStringAsFixed(2) ?? '') : old.amount.abs().toStringAsFixed(2));
    bool isIncome = old != null ? old.amount > 0 : (parsedSms?.isIncome ?? false);
    DateTime date = old?.date ?? DateTime.now();
    final result = await showDialog<Movement>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      backgroundColor: panel, title: Text(old == null ? 'Nuevo movimiento' : 'Editar movimiento'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        SegmentedButton<bool>(segments: const [
          ButtonSegment(value: false, label: Text('Gasto')),
          ButtonSegment(value: true, label: Text('Ingreso')),
        ], selected: {isIncome}, onSelectionChanged: (v) => refresh(() => isIncome = v.first)),
        const SizedBox(height: 12),
        TextField(controller: name, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Establecimiento o concepto')),
        const SizedBox(height: 10),
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Importe', suffixText: '€')),
        ListTile(contentPadding: EdgeInsets.zero, title: const Text('Fecha'), subtitle: Text(dateText(date)), trailing: const Icon(Icons.calendar_month),
          onTap: () async { final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime.now().add(const Duration(days: 365))); if (d != null) refresh(() => date = DateTime(d.year,d.month,d.day,date.hour,date.minute)); }),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(onPressed: () {
          final a = double.tryParse(amount.text.trim().replaceAll(',','.'));
          if (name.text.trim().isEmpty || a == null || !a.isFinite || a <= 0) { _toast('Introduce un concepto y un importe válido.'); return; }
          Navigator.pop(ctx, Movement(id: old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
            name: name.text.trim().toUpperCase(), amount: isIncome ? a : -a, date: date,
            source: sms == null ? (old?.source ?? 'Manual') : 'Ruralvía', raw: sms == null ? old?.raw : BankSmsParser.sanitize(sms), pendingConfirmation: false));
        }, child: const Text('Guardar')),
      ])));
    name.dispose(); amount.dispose();
    if (result == null) return;
    setState(() { final i = movements.indexWhere((m) => m.id == result.id); if (i < 0) { movements.add(result); } else { movements[i] = result; } movements.sort((a,b) => b.date.compareTo(a.date)); });
    await _save();
  }

  Future<void> _delete(Movement m) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: panel, title: const Text('Eliminar movimiento'), content: Text('¿Eliminar ${m.name}?'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Eliminar'))]));
    if (ok != true) return;
    setState(() => movements.removeWhere((x) => x.id == m.id)); await _save();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: loading ? const Center(child: CircularProgressIndicator(color: mint)) :
      IndexedStack(index: tab, children: [_home(), _history(), _savings()])),
    floatingActionButton: loading ? null : FloatingActionButton(backgroundColor: mint, foregroundColor: bg, onPressed: () => _edit(), child: const Icon(Icons.add)),
    bottomNavigationBar: NavigationBar(backgroundColor: panel, selectedIndex: tab,
      indicatorColor: mint.withValues(alpha: .15), onDestinationSelected: (v) => setState(() => tab = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'Inicio'),
        NavigationDestination(icon: Icon(Icons.receipt_long_rounded), label: 'Movimientos'),
        NavigationDestination(icon: Icon(Icons.savings_outlined), label: 'Ahorro'),
      ]));

  Widget _home() => ListView(padding: const EdgeInsets.all(20), children: [
    const Row(children: [Icon(Icons.account_balance_wallet_rounded, color: mint, size: 34), SizedBox(width: 12),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('MONETRA', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 2)),
        Text('PERSONAL FINANCE · SMART SAVINGS', style: TextStyle(fontSize: 8, color: muted, letterSpacing: 1))])]),
    const SizedBox(height: 28), const Text('RESUMEN DE ESTE MES', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 2)),
    const SizedBox(height: 12),
    Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFF1D3A35),Color(0xFF17252A)]),
      borderRadius: BorderRadius.circular(24), border: Border.all(color: mint.withValues(alpha: .2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('DISPONIBLE TRAS GASTOS Y AHORRO OBJETIVO', style: TextStyle(color: Color(0xFFB8D7CC),fontSize: 10)),
        const SizedBox(height: 8), Text(money(available), style: const TextStyle(fontSize: 32,fontWeight: FontWeight.w800)),
        const SizedBox(height: 20), Row(children: [
          Expanded(child: _metric('INGRESOS',money(income))), Expanded(child: _metric('GASTOS',money(expenses)))]) ])),
    const SizedBox(height: 24), Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      const Text('Movimientos recientes',style: TextStyle(fontSize: 17,fontWeight: FontWeight.w700)),
      TextButton(onPressed: () => setState(() => tab=1), child: const Text('Ver todos'))]),
    if (thisMonth.isEmpty) _empty('Aún no hay movimientos este mes.') else ...thisMonth.take(4).map(_tile),
    const SizedBox(height: 12), _goalCard(),
  ]);

  Widget _metric(String label,String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label,style: const TextStyle(color: Color(0xFFB8D7CC),fontSize: 9,letterSpacing: 1)),
    const SizedBox(height: 4),Text(value,style: const TextStyle(fontWeight: FontWeight.w700))]);

  Widget _tile(Movement m) => Dismissible(key: ValueKey(m.id), direction: DismissDirection.endToStart,
    background: Container(alignment: Alignment.centerRight,padding: const EdgeInsets.only(right: 18),
      margin: const EdgeInsets.only(bottom: 9),decoration: BoxDecoration(color: Colors.red.shade900,borderRadius: BorderRadius.circular(16)),
      child: const Icon(Icons.delete_outline)),
    confirmDismiss: (_) async { await _delete(m); return false; },
    child: InkWell(onTap: () => _edit(old:m), onLongPress: () => _delete(m),
      child: Container(margin: const EdgeInsets.only(bottom: 9),padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: panel,borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Icon(m.amount > 0 ? Icons.south_west_rounded : Icons.north_east_rounded,
            color: m.amount > 0 ? mint : const Color(0xFFE6A18E)),
          const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
            Text(m.name,style: const TextStyle(fontWeight: FontWeight.w700,fontSize: 13)),
            Text('${dateText(m.date)} · ${m.source}',style: const TextStyle(color: muted,fontSize: 10)),
            if (m.pendingConfirmation) const Text('PENDIENTE DE CONFIRMACIÓN', style: TextStyle(color: Color(0xFFE6B86A), fontSize: 9, fontWeight: FontWeight.w700))])),
          Text('${m.amount > 0 ? '+' : '−'}${money(m.amount.abs())}',
            style: TextStyle(fontWeight: FontWeight.w700,color: m.amount > 0 ? mint : Colors.white)),
        ]))));

  Widget _empty(String s) => Container(padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(color: panel,borderRadius: BorderRadius.circular(18)),
    child: Text(s,textAlign: TextAlign.center,style: const TextStyle(color: muted)));

  Widget _goalCard() => Container(padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: panel,borderRadius: BorderRadius.circular(20)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
      const Text('OBJETIVO DE AHORRO',style: TextStyle(color: muted,fontSize: 10,letterSpacing: 1.5)),
      const SizedBox(height: 10),Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,children: [
        const Text('Meta mensual'),Text(money(goal),style: const TextStyle(color: mint,fontWeight: FontWeight.w700))]),
      const SizedBox(height: 12),LinearProgressIndicator(value: goal == 0 ? 0 : ((income-expenses).clamp(0,goal)/goal),
        minHeight: 7,backgroundColor: const Color(0xFF252C39),color: mint),
      const SizedBox(height: 8),Text('Balance del mes antes del ahorro: ${money(income-expenses)}',
        style: const TextStyle(color: muted,fontSize: 11))]));

  Widget _history() {
    final all = [...movements]..sort((a,b) => b.date.compareTo(a.date));
    return ListView(padding: const EdgeInsets.all(20),children: [
      const Text('Movimientos',style: TextStyle(fontSize: 27,fontWeight: FontWeight.w800)),
      const SizedBox(height: 5),const Text('Tus ingresos y gastos, operación por operación.',style: TextStyle(color: muted)),
      const SizedBox(height: 18),Text('HISTORIAL · ${all.length} MOVIMIENTOS',style: const TextStyle(color: muted,fontSize: 10,letterSpacing: 1.5)),
      const SizedBox(height: 12),if (all.isEmpty) _empty('Los movimientos que añadas o importes aparecerán aquí.') else ...all.map(_tile)]);
  }

  Widget _savings() => ListView(padding: const EdgeInsets.all(20),children: [
    const Text('Ahorro',style: TextStyle(fontSize: 27,fontWeight: FontWeight.w800)),
    const SizedBox(height: 6),const Text('Tu objetivo, siempre bajo control.',style: TextStyle(color: muted)),
    const SizedBox(height: 24),Container(padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: panel,borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
        const Text('OBJETIVO MENSUAL',style: TextStyle(color: muted,fontSize: 10,letterSpacing: 1.5)),
        const SizedBox(height: 10),Text(money(goal),style: const TextStyle(fontSize: 32,fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),const Text('Ajusta cuánto quieres reservar cada mes.',style: TextStyle(color: muted,fontSize: 12)),
        Slider(value: goal.clamp(0,5000).toDouble(),min: 0,max: 5000,divisions: 100,
          onChanged: (v) { setState(() => goal=v); _save(); })])),
    const SizedBox(height: 18),Container(padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: panel,borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
        const Text('BALANCE DEL MES',style: TextStyle(color: muted,fontSize: 10,letterSpacing: 1.5)),
        const SizedBox(height: 8),Text(money(income-expenses),style: const TextStyle(fontSize: 25,fontWeight: FontWeight.w700)),
        const Text('Ingresos registrados menos gastos registrados.',style: TextStyle(color: muted,fontSize: 11))]))]);
}
