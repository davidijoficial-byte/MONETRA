// ignore_for_file: non_const_argument_for_const_parameter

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
const coral = Color(0xFFE6A18E);

const Map<String,String> currencySymbols = {'EUR':'€','USD':'\

const List<IconData> categoryIcons = [
  Icons.restaurant, Icons.shopping_bag, Icons.home, Icons.directions_car,
  Icons.local_gas_station, Icons.medical_services, Icons.sports_esports,
  Icons.movie, Icons.pets, Icons.flight, Icons.school, Icons.work,
  Icons.savings, Icons.payments, Icons.card_giftcard, Icons.receipt_long,
  Icons.account_balance, Icons.fitness_center, Icons.coffee, Icons.category,
  Icons.work_outline, Icons.payments_outlined, Icons.home_outlined,
  Icons.shopping_bag_outlined, Icons.sports_esports_outlined,
  Icons.medical_services_outlined, Icons.receipt_long_outlined,
  Icons.category_outlined,
];

IconData categoryIconForCode(int code) {
  for (final icon in categoryIcons) {
    if (icon.codePoint == code) return icon;
  }
  return Icons.category_outlined;
}

class MoneyCategory {
  const MoneyCategory({required this.id, required this.name, required this.type, required this.iconCode, required this.colorValue});
  final String id, name, type;
  final int iconCode, colorValue;
    IconData get icon => categoryIconForCode(iconCode);
  Color get color => Color(colorValue);
  Map<String, dynamic> toJson() => {'id':id,'name':name,'type':type,'iconCode':iconCode,'colorValue':colorValue};
  factory MoneyCategory.fromJson(Map<String,dynamic> j) => MoneyCategory(
    id: j['id'] as String, name: j['name'] as String, type: j['type'] as String,
    iconCode: (j['iconCode'] as num).toInt(), colorValue: (j['colorValue'] as num).toInt());
}

List<MoneyCategory> defaultCategories() => [
  MoneyCategory(id:'salary',name:'Nómina',type:'income',iconCode:Icons.work_outline.codePoint,colorValue:0xFF72E0B2),
  MoneyCategory(id:'other_income',name:'Otros ingresos',type:'income',iconCode:Icons.payments_outlined.codePoint,colorValue:0xFF80CBC4),
  MoneyCategory(id:'food',name:'Alimentación',type:'expense',iconCode:Icons.restaurant.codePoint,colorValue:0xFFFFB74D),
  MoneyCategory(id:'transport',name:'Transporte',type:'expense',iconCode:Icons.directions_car.codePoint,colorValue:0xFF64B5F6),
  MoneyCategory(id:'home',name:'Hogar',type:'expense',iconCode:Icons.home_outlined.codePoint,colorValue:0xFFBA68C5),
  MoneyCategory(id:'shopping',name:'Compras',type:'expense',iconCode:Icons.shopping_bag_outlined.codePoint,colorValue:0xFFCE93D8),
  MoneyCategory(id:'leisure',name:'Ocio',type:'expense',iconCode:Icons.sports_esports_outlined.codePoint,colorValue:0xFFFFD54F),
  MoneyCategory(id:'health',name:'Salud',type:'expense',iconCode:Icons.medical_services_outlined.codePoint,colorValue:0xFFEF9A9A),
  MoneyCategory(id:'other_expense',name:'Otros gastos',type:'expense',iconCode:Icons.receipt_long_outlined.codePoint,colorValue:0xFFB0BEC5),
];

class Movement {
  Movement({required this.id, required this.name, required this.amount, required this.date, this.source = 'Manual', this.raw, this.pendingConfirmation = false, this.categoryId = '', this.currency = 'EUR'});
  final String id, name, source, categoryId, currency;
  final double amount;
  final DateTime date;
  final String? raw;
  final bool pendingConfirmation;
  Map<String, dynamic> toJson() => {'id':id,'name':name,'amount':amount,'date':date.toIso8601String(),'source':source,'raw':raw,'pendingConfirmation':pendingConfirmation,'categoryId':categoryId,'currency':currency};
  factory Movement.fromJson(Map<String, dynamic> j) => Movement(
    id:j['id'] as String, name:j['name'] as String, amount:(j['amount'] as num).toDouble(),
    date:DateTime.parse(j['date'] as String), source:(j['source'] as String?) ?? 'Manual',
    raw:j['raw'] as String?, pendingConfirmation:j['pendingConfirmation'] as bool? ?? false,
    categoryId:(j['categoryId'] as String?) ?? '', currency:(j['currency'] as String?) ?? 'EUR');
}

class MonetraApp extends StatelessWidget {
  const MonetraApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title:'MONETRA', debugShowCheckedModeBanner:false,
    theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:bg,
      colorScheme:const ColorScheme.dark(primary:mint,surface:panel),useMaterial3:true),
    home:const HomeScreen());
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _dataKey = 'monetra_movements_v1';
  static const _categoryKey = 'monetra_categories_v1';
  List<Movement> movements = [];
  List<MoneyCategory> categories = defaultCategories();
  int tab = 0;
  bool loading = true;
  late final AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  String? _queuedIncomingText;

  @override
  void initState() {
    super.initState();
    _appLinks = AppLinks();
    _linkSubscription = _appLinks.uriLinkStream.listen(_handleIncomingUri,onError:(Object _) {});
    _load().then((_) async {
      final queued = _queuedIncomingText;
      _queuedIncomingText = null;
      if (queued != null) await _importRuralviaNotification(queued);
      await _readInitialLink();
    });
  }

  @override
  void dispose() { _linkSubscription?.cancel(); super.dispose(); }

  Future<void> _readInitialLink() async {
    try { final uri = await _appLinks.getInitialLink(); if (uri != null) await _handleIncomingUri(uri); }
    catch (_) { _toast('No se pudo abrir el aviso recibido desde Atajos.'); }
  }

  Future<void> _handleIncomingUri(Uri uri) async {
    final valid = uri.scheme == 'monetra' && (uri.host == 'import' || uri.path == '/import');
    if (!valid) return;
    final text = uri.queryParameters['text']?.trim();
    if (text == null || text.isEmpty) { _toast('El enlace de Atajos no contiene el texto de la notificación.'); return; }
    if (loading) { _queuedIncomingText = text; return; }
    await _importRuralviaNotification(text);
  }

  String _defaultCategory(String type) => type == 'income' ? 'other_income' : 'other_expense';

  Future<void> _importRuralviaNotification(String notificationText) async {
    final safeText = BankSmsParser.sanitize(notificationText);
    final now = DateTime.now();
    if (movements.any((m) => m.source == 'Ruralvía' && m.raw == safeText && now.difference(m.date).inSeconds.abs() <= 120)) {
      _toast('Esta notificación de Ruralvía ya está registrada.'); return;
    }
    final parsed = BankSmsParser.parse(notificationText);
    if (parsed.amount == null || parsed.merchant.isEmpty) {
      _toast('He recibido el aviso, pero necesito revisar su formato para extraer bien el comercio y el importe.');
      await _edit(sms:notificationText); return;
    }
    final movement = Movement(id:DateTime.now().microsecondsSinceEpoch.toString(),
      name:parsed.merchant.toUpperCase(),amount:parsed.isIncome ? parsed.amount! : -parsed.amount!,
      date:now,source:'Ruralvía',raw:safeText,pendingConfirmation:false,
      categoryId:_defaultCategory(parsed.isIncome ? 'income' : 'expense'));
    setState(() { movements.add(movement); movements.sort((a,b) => b.date.compareTo(a.date)); });
    await _save(); _toast('Movimiento de Ruralvía registrado.');
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_dataKey);
      final list = raw == null ? <Movement>[] : (jsonDecode(raw) as List)
        .map((e) => Movement.fromJson(Map<String,dynamic>.from(e as Map))).toList();
      final rawCats = p.getString(_categoryKey);
      final loadedCats = rawCats == null ? defaultCategories() : (jsonDecode(rawCats) as List)
        .map((e) => MoneyCategory.fromJson(Map<String,dynamic>.from(e as Map))).toList();
      if (loadedCats.isEmpty) loadedCats.addAll(defaultCategories());
      // Corrige los iconos de las categorías integradas en instalaciones anteriores.
      // Se conservan sus nombres, tipos y colores; los iconos se pueden volver a personalizar después.
      final refreshedDefaults = {for (final c in defaultCategories()) c.id:c};
      for (var i = 0; i < loadedCats.length; i++) {
        final c = loadedCats[i];
        final fresh = refreshedDefaults[c.id];
        if (fresh != null) {
          loadedCats[i] = MoneyCategory(id:c.id,name:c.name,type:c.type,
            iconCode:fresh.iconCode,colorValue:c.colorValue);
        }
      }
      final validIds = loadedCats.map((c) => c.id).toSet();
      final migrated = list.map((m) {
        if (m.categoryId.isNotEmpty && validIds.contains(m.categoryId)) return m;
        return Movement(id:m.id,name:m.name,amount:m.amount,date:m.date,source:m.source,raw:m.raw,
          pendingConfirmation:m.pendingConfirmation,categoryId:_defaultCategory(m.amount >= 0 ? 'income' : 'expense'),currency:m.currency);
      }).toList()..sort((a,b) => b.date.compareTo(a.date));
      if (!mounted) return;
      setState(() { movements = migrated; categories = loadedCats; loading = false; });
      await _save();
    } catch (_) {
      if (mounted) setState(() => loading = false);
      _toast('No se pudieron cargar los datos guardados.');
    }
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_dataKey,jsonEncode(movements.map((e) => e.toJson()).toList()));
    await p.setString(_categoryKey,jsonEncode(categories.map((e) => e.toJson()).toList()));
  }

  bool _thisMonth(DateTime d) { final n = DateTime.now(); return d.year == n.year && d.month == n.month; }
  List<Movement> get thisMonth => movements.where((m) => _thisMonth(m.date) && !m.pendingConfirmation && m.currency == 'EUR').toList();
  double get income => thisMonth.where((m) => m.amount > 0).fold(0,(s,m) => s + m.amount);
  double get expenses => thisMonth.where((m) => m.amount < 0).fold(0,(s,m) => s + m.amount.abs());
  String money(double v) => v.toStringAsFixed(2).replaceAll('.',',') + ' €';
  String moneyInCurrency(double v, String currency) => v.toStringAsFixed(2).replaceAll('.',',') + ' ' + (currencySymbols[currency] ?? currency);
  String dateText(DateTime d) => d.day.toString().padLeft(2,'0') + '/' + d.month.toString().padLeft(2,'0') + '/' + d.year.toString();
  void _toast(String s) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s))); }
  MoneyCategory? _category(String id) { for (final c in categories) { if (c.id == id) return c; } return null; }

  Future<void> _edit({Movement? old,String? sms}) async {
    final parsed = sms == null ? null : BankSmsParser.parse(sms);
    final name = TextEditingController(text:old?.name ?? parsed?.merchant ?? '');
    final amount = TextEditingController(text:old == null ? (parsed?.amount?.toStringAsFixed(2) ?? '') : old.amount.abs().toStringAsFixed(2));
    bool isIncome = old != null ? old.amount > 0 : (parsed?.isIncome ?? false);
    DateTime date = old?.date ?? DateTime.now();
    String categoryId = old?.categoryId ?? _defaultCategory(isIncome ? 'income' : 'expense');
    String currency = old?.currency ?? 'EUR';
    final result = await showDialog<Movement>(context:context,builder:(ctx) => StatefulBuilder(builder:(ctx,refresh) {
      final choices = categories.where((c) => c.type == (isIncome ? 'income' : 'expense')).toList();
      if (!choices.any((c) => c.id == categoryId)) categoryId = _defaultCategory(isIncome ? 'income' : 'expense');
      return AlertDialog(backgroundColor:panel,title:Text(old == null ? 'Nuevo movimiento' : 'Editar movimiento'),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:Text('Gasto')),ButtonSegment(value:true,label:Text('Ingreso'))],
            selected:{isIncome},onSelectionChanged:(v) => refresh(() { isIncome=v.first; categoryId=_defaultCategory(isIncome ? 'income' : 'expense'); })),
          const SizedBox(height:12),
          TextField(controller:name,textCapitalization:TextCapitalization.characters,decoration:const InputDecoration(labelText:'Establecimiento o concepto')),
          const SizedBox(height:10),
          TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:'Importe',suffixText:currencySymbols[currency] ?? currency)),
          const SizedBox(height:8),
          DropdownButtonFormField<String>(initialValue:currencySymbols.containsKey(currency) ? currency : 'EUR',
            decoration:const InputDecoration(labelText:'Divisa'),
            items:currencyNames.entries.map((e) => DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),
            onChanged:(v) { if (v != null) refresh(() => currency=v); }),
          const SizedBox(height:8),
          DropdownButtonFormField<String>(initialValue:choices.any((c) => c.id == categoryId) ? categoryId : choices.first.id,
            decoration:const InputDecoration(labelText:'Categoría'),
            items:choices.map((c) => DropdownMenuItem(value:c.id,child:Row(children:[Icon(c.icon,color:c.color,size:19),const SizedBox(width:9),Text(c.name)]))).toList(),
            onChanged:(v) { if (v != null) refresh(() => categoryId=v); }),
          ListTile(contentPadding:EdgeInsets.zero,title:const Text('Fecha'),subtitle:Text(dateText(date)),trailing:const Icon(Icons.calendar_month),
            onTap:() async { final d=await showDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime.now().add(const Duration(days:365))); if (d != null) refresh(() => date=DateTime(d.year,d.month,d.day,date.hour,date.minute)); }),
        ])),
        actions:[TextButton(onPressed:() => Navigator.pop(ctx),child:const Text('Cancelar')),
          FilledButton(onPressed:() {
            final a=double.tryParse(amount.text.trim().replaceAll(',','.'));
            if (name.text.trim().isEmpty || a == null || !a.isFinite || a <= 0) { _toast('Introduce un concepto y un importe válido.'); return; }
            Navigator.pop(ctx,Movement(id:old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
              name:name.text.trim().toUpperCase(),amount:isIncome ? a : -a,date:date,
              source:sms == null ? (old?.source ?? 'Manual') : 'Ruralvía',
              raw:sms == null ? old?.raw : BankSmsParser.sanitize(sms),pendingConfirmation:false,
              categoryId:categoryId,currency:currency));
          },child:const Text('Guardar'))]);
    }));
    name.dispose(); amount.dispose();
    if (result == null) return;
    setState(() { final i=movements.indexWhere((m) => m.id == result.id); if (i < 0) { movements.add(result); } else { movements[i]=result; } movements.sort((a,b) => b.date.compareTo(a.date)); });
    await _save();
  }

  Future<void> _delete(Movement m) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx) => AlertDialog(backgroundColor:panel,
      title:const Text('Eliminar movimiento'),content:Text('¿Eliminar ' + m.name + '?'),
      actions:[TextButton(onPressed:() => Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:() => Navigator.pop(ctx,true),child:const Text('Eliminar'))]));
    if (ok != true) return;
    setState(() => movements.removeWhere((x) => x.id == m.id)); await _save();
  }

  Future<void> _editCategory({MoneyCategory? old}) async {
    final name=TextEditingController(text:old?.name ?? '');
    String type=old?.type ?? 'expense';
    int iconCode=old?.iconCode ?? Icons.category_outlined.codePoint;
    int colorValue=old?.colorValue ?? mint.value;
    const icons=categoryIcons;
    const colors=[0xFF72E0B2,0xFF80CBC4,0xFF64B5F6,0xFFCE93D8,0xFFFFB74D,0xFFE6A18E,0xFFFFD54F,0xFF90A4AE,0xFF81C784,0xFF7986CB];
    await showDialog<void>(context:context,builder:(ctx) => StatefulBuilder(builder:(ctx,refresh) => AlertDialog(
      backgroundColor:panel,title:Text(old == null ? 'Nueva categoría' : 'Editar categoría'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'Nombre')),
        const SizedBox(height:14),const Text('Tipo'),
        SegmentedButton<String>(segments:const [ButtonSegment(value:'expense',label:Text('Gasto')),ButtonSegment(value:'income',label:Text('Ingreso'))],
          selected:{type},onSelectionChanged:(v) => refresh(() => type=v.first)),
        const SizedBox(height:16),const Text('Icono'),
        Wrap(spacing:8,runSpacing:8,children:icons.map((ic) => InkWell(onTap:() => refresh(() => iconCode=ic.codePoint),
          child:Container(width:40,height:40,decoration:BoxDecoration(color:iconCode == ic.codePoint ? mint.withValues(alpha:.2) : bg,borderRadius:BorderRadius.circular(10),border:Border.all(color:iconCode == ic.codePoint ? mint : Colors.white10)),
            child:Icon(ic,color:iconCode == ic.codePoint ? mint : muted,size:20)))).toList()),
        const SizedBox(height:16),const Text('Color'),
        Wrap(spacing:10,children:colors.map((c) => InkWell(onTap:() => refresh(() => colorValue=c),
          child:Container(width:28,height:28,decoration:BoxDecoration(color:Color(c),shape:BoxShape.circle,border:Border.all(color:colorValue == c ? Colors.white : Colors.transparent,width:3))))).toList()),
      ])),
      actions:[TextButton(onPressed:() => Navigator.pop(ctx),child:const Text('Cancelar')),
        FilledButton(onPressed:() {
          if (name.text.trim().isEmpty) { _toast('Escribe un nombre para la categoría.'); return; }
          final id=old?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
          final updated=MoneyCategory(id:id,name:name.text.trim(),type:type,iconCode:iconCode,colorValue:colorValue);
          setState(() {
            if (old == null) { categories.add(updated); }
            else {
              final index=categories.indexWhere((c) => c.id == old.id);
              categories[index]=updated;
              if (old.type != type) {
                final fallback=_defaultCategory(old.type);
                movements=movements.map((m) => m.categoryId == old.id
                  ? Movement(id:m.id,name:m.name,amount:m.amount,date:m.date,source:m.source,raw:m.raw,pendingConfirmation:m.pendingConfirmation,categoryId:fallback,currency:m.currency) : m).toList();
              }
            }
          });
          _save(); Navigator.pop(ctx);
        },child:const Text('Guardar'))])));
    name.dispose();
  }

  Future<void> _deleteCategory(MoneyCategory c) async {
    if (c.id == 'other_income' || c.id == 'other_expense') { _toast('Esta categoría predeterminada no se puede eliminar.'); return; }
    final fallback=_defaultCategory(c.type);
    final count=movements.where((m) => m.categoryId == c.id).length;
    final ok=await showDialog<bool>(context:context,builder:(ctx) => AlertDialog(backgroundColor:panel,
      title:const Text('Eliminar categoría'),content:Text(count == 0 ? '¿Eliminar ' + c.name + '?' : 'Hay ' + count.toString() + ' movimientos en ' + c.name + '. Se moverán a la categoría predeterminada.'),
      actions:[TextButton(onPressed:() => Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:() => Navigator.pop(ctx,true),child:const Text('Eliminar'))]));
    if (ok != true) return;
    setState(() {
      categories.removeWhere((x) => x.id == c.id);
      movements=movements.map((m) => m.categoryId == c.id
        ? Movement(id:m.id,name:m.name,amount:m.amount,date:m.date,source:m.source,raw:m.raw,pendingConfirmation:m.pendingConfirmation,categoryId:fallback,currency:m.currency) : m).toList();
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body:SafeArea(child:loading ? const Center(child:CircularProgressIndicator(color:mint)) :
      IndexedStack(index:tab,children:[_home(),_history(),_reports(),_categoryScreen()])),
    floatingActionButton:loading || tab == 3 ? null : FloatingActionButton(backgroundColor:mint,foregroundColor:bg,onPressed:() => _edit(),child:const Icon(Icons.add)),
    bottomNavigationBar:NavigationBar(backgroundColor:panel,selectedIndex:tab,indicatorColor:mint.withValues(alpha:.15),
      onDestinationSelected:(v) => setState(() => tab=v),destinations:const [
        NavigationDestination(icon:Icon(Icons.grid_view_rounded),label:'Inicio'),
        NavigationDestination(icon:Icon(Icons.receipt_long_rounded),label:'Movimientos'),
        NavigationDestination(icon:Icon(Icons.insights_rounded),label:'Informes'),
        NavigationDestination(icon:Icon(Icons.category_outlined),label:'Categorías')]));

  Widget _home() => ListView(padding:const EdgeInsets.all(20),children:[
    const Row(children:[Icon(Icons.account_balance_wallet_rounded,color:mint,size:34),SizedBox(width:12),
      Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('MONETRA',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800,letterSpacing:2)),
        Text('PERSONAL FINANCE · SMART MONEY',style:TextStyle(fontSize:8,color:muted,letterSpacing:1))])]),
    const SizedBox(height:28),const Text('RESUMEN DE ESTE MES',style:TextStyle(color:muted,fontSize:11,letterSpacing:2)),
    const SizedBox(height:12),Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(
      gradient:const LinearGradient(colors:[Color(0xFF1D3A35),Color(0xFF17252A)]),
      borderRadius:BorderRadius.circular(24),border:Border.all(color:mint.withValues(alpha:.2))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('BALANCE DEL MES',style:TextStyle(color:Color(0xFFB8D7CC),fontSize:10)),
        const SizedBox(height:8),Text(money(income-expenses),style:const TextStyle(fontSize:32,fontWeight:FontWeight.w800)),
        const SizedBox(height:20),Row(children:[Expanded(child:_metric('INGRESOS',money(income))),Expanded(child:_metric('GASTOS',money(expenses)))])])),
    const SizedBox(height:24),Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
      const Text('Movimientos recientes',style:TextStyle(fontSize:17,fontWeight:FontWeight.w700)),
      TextButton(onPressed:() => setState(() => tab=1),child:const Text('Ver todos'))]),
    if (thisMonth.isEmpty) _empty('Aún no hay movimientos este mes.') else ...thisMonth.take(5).map(_tile),
  ]);

  Widget _metric(String label,String value) => Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:const TextStyle(color:Color(0xFFB8D7CC),fontSize:9,letterSpacing:1)),
    const SizedBox(height:4),Text(value,style:const TextStyle(fontWeight:FontWeight.w700))]);

  Widget _tile(Movement m) {
    final cat=_category(m.categoryId);
    return Dismissible(key:ValueKey(m.id),direction:DismissDirection.endToStart,
      background:Container(alignment:Alignment.centerRight,padding:const EdgeInsets.only(right:18),margin:const EdgeInsets.only(bottom:9),
        decoration:BoxDecoration(color:Colors.red.shade900,borderRadius:BorderRadius.circular(16)),child:const Icon(Icons.delete_outline)),
      confirmDismiss:(_) async { await _delete(m); return false; },
      child:InkWell(onTap:() => _edit(old:m),onLongPress:() => _delete(m),
        child:Container(margin:const EdgeInsets.only(bottom:9),padding:const EdgeInsets.all(14),
          decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16)),
          child:Row(children:[
            Container(width:40,height:40,decoration:BoxDecoration(color:(cat?.color ?? muted).withValues(alpha:.13),borderRadius:BorderRadius.circular(12)),
              child:Icon(cat?.icon ?? (m.amount > 0 ? Icons.south_west : Icons.north_east),color:cat?.color ?? muted,size:20)),
            const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(m.name,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:13)),
              Text((cat?.name ?? 'Sin categoría') + ' · ' + dateText(m.date) + ' · ' + m.source,style:const TextStyle(color:muted,fontSize:10)),
              if (m.pendingConfirmation) const Text('PENDIENTE DE CONFIRMACIÓN',style:TextStyle(color:Color(0xFFE6B86A),fontSize:9,fontWeight:FontWeight.w700))])),
            Text((m.amount > 0 ? '+' : '−') + moneyInCurrency(m.amount.abs(),m.currency),style:TextStyle(fontWeight:FontWeight.w700,color:m.amount > 0 ? mint : Colors.white))
          ]))));
  }

  Widget _empty(String s) => Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(18)),
    child:Text(s,textAlign:TextAlign.center,style:const TextStyle(color:muted)));

  Widget _history() {
    final all=[...movements]..sort((a,b) => b.date.compareTo(a.date));
    return ListView(padding:const EdgeInsets.all(20),children:[
      const Text('Movimientos',style:TextStyle(fontSize:27,fontWeight:FontWeight.w800)),
      const SizedBox(height:5),const Text('Tus ingresos y gastos, operación por operación.',style:TextStyle(color:muted)),
      const SizedBox(height:18),Text('HISTORIAL · ' + all.length.toString() + ' MOVIMIENTOS',style:const TextStyle(color:muted,fontSize:10,letterSpacing:1.5)),
      const SizedBox(height:12),if (all.isEmpty) _empty('Los movimientos que añadas o importes aparecerán aquí.') else ...all.map(_tile)]);
  }

  Widget _reports() {
    final list=thisMonth;
    final byCategory=<String,double>{};
    for (final m in list.where((x) => x.amount < 0)) { byCategory[m.categoryId]=(byCategory[m.categoryId] ?? 0)+m.amount.abs(); }
    final sorted=byCategory.entries.toList()..sort((a,b) => b.value.compareTo(a.value));
    final maxValue=sorted.isEmpty ? 1.0 : sorted.first.value;
    return ListView(padding:const EdgeInsets.all(20),children:[
      const Text('Informes',style:TextStyle(fontSize:27,fontWeight:FontWeight.w800)),
      const SizedBox(height:5),const Text('Análisis de tus gastos de este mes.',style:TextStyle(color:muted)),
      const SizedBox(height:20),Row(children:[
        Expanded(child:_reportMetric('INGRESOS',income,mint)),const SizedBox(width:10),Expanded(child:_reportMetric('GASTOS',expenses,coral))]),
      const SizedBox(height:24),const Text('GASTOS POR CATEGORÍA',style:TextStyle(color:muted,fontSize:10,letterSpacing:1.5)),
      const SizedBox(height:12),if (sorted.isEmpty) _empty('Todavía no hay gastos para analizar.') else ...sorted.map((entry) {
        final c=_category(entry.key); final value=entry.value;
        return Padding(padding:const EdgeInsets.only(bottom:16),child:Column(children:[
          Row(children:[Icon(c?.icon ?? Icons.category,color:c?.color ?? muted,size:18),const SizedBox(width:9),
            Expanded(child:Text(c?.name ?? 'Sin categoría',style:const TextStyle(fontWeight:FontWeight.w600))),
            Text(money(value),style:const TextStyle(fontWeight:FontWeight.w700))]),
          const SizedBox(height:8),ClipRRect(borderRadius:BorderRadius.circular(8),child:LinearProgressIndicator(value:value/maxValue,minHeight:8,backgroundColor:panel,color:c?.color ?? mint))
        ]));
      }),
      const SizedBox(height:8),const Text('El informe actual agrupa los movimientos en euros del mes en curso.',style:TextStyle(color:muted,fontSize:11))
    ]);
  }

  Widget _reportMetric(String label,double value,Color color) => Container(padding:const EdgeInsets.all(16),
    decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(18)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(label,style:const TextStyle(color:muted,fontSize:10,letterSpacing:1)),
      const SizedBox(height:8),Text(money(value),style:TextStyle(color:color,fontSize:20,fontWeight:FontWeight.w800))]));

  Widget _categoryScreen() {
    final incomeCats=categories.where((c) => c.type == 'income').toList();
    final expenseCats=categories.where((c) => c.type == 'expense').toList();
    Widget section(String title,List<MoneyCategory> items) => Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(title,style:const TextStyle(color:muted,fontSize:10,letterSpacing:1.5)),
      const SizedBox(height:10),...items.map((c) => Container(margin:const EdgeInsets.only(bottom:8),padding:const EdgeInsets.symmetric(horizontal:13,vertical:10),
        decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(14)),
        child:Row(children:[Container(width:38,height:38,decoration:BoxDecoration(color:c.color.withValues(alpha:.14),borderRadius:BorderRadius.circular(11)),child:Icon(c.icon,color:c.color)),
          const SizedBox(width:12),Expanded(child:Text(c.name,style:const TextStyle(fontWeight:FontWeight.w600))),
          IconButton(onPressed:() => _editCategory(old:c),icon:const Icon(Icons.edit_outlined,color:muted,size:20)),
          IconButton(onPressed:() => _deleteCategory(c),icon:const Icon(Icons.delete_outline,color:coral,size:20))])))]);
    return ListView(padding:const EdgeInsets.all(20),children:[
      Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
        const Text('Categorías',style:TextStyle(fontSize:27,fontWeight:FontWeight.w800)),
        FilledButton.icon(onPressed:() => _editCategory(),icon:const Icon(Icons.add,size:18),label:const Text('Añadir'))]),
      const SizedBox(height:6),const Text('Personaliza nombres, iconos, colores y tipo.',style:TextStyle(color:muted)),
      const SizedBox(height:22),section('INGRESOS',incomeCats),const SizedBox(height:22),section('GASTOS',expenseCats)
    ]);
  }
}
,'GBP':'£','CHF':'CHF'};
const Map<String,String> currencyNames = {'EUR':'Euro (€)','USD':'Dólar estadounidense (\$)','GBP':'Libra esterlina (£)','CHF':'Franco suizo (CHF)'};

const List<IconData> categoryIcons = [
  Icons.restaurant, Icons.shopping_bag, Icons.home, Icons.directions_car,
  Icons.local_gas_station, Icons.medical_services, Icons.sports_esports,
  Icons.movie, Icons.pets, Icons.flight, Icons.school, Icons.work,
  Icons.savings, Icons.payments, Icons.card_giftcard, Icons.receipt_long,
  Icons.account_balance, Icons.fitness_center, Icons.coffee, Icons.category,
  Icons.work_outline, Icons.payments_outlined, Icons.home_outlined,
  Icons.shopping_bag_outlined, Icons.sports_esports_outlined,
  Icons.medical_services_outlined, Icons.receipt_long_outlined,
  Icons.category_outlined,
];

IconData categoryIconForCode(int code) {
  for (final icon in categoryIcons) {
    if (icon.codePoint == code) return icon;
  }
  return Icons.category_outlined;
}

class MoneyCategory {
  const MoneyCategory({required this.id, required this.name, required this.type, required this.iconCode, required this.colorValue});
  final String id, name, type;
  final int iconCode, colorValue;
    IconData get icon => categoryIconForCode(iconCode);
  Color get color => Color(colorValue);
  Map<String, dynamic> toJson() => {'id':id,'name':name,'type':type,'iconCode':iconCode,'colorValue':colorValue};
  factory MoneyCategory.fromJson(Map<String,dynamic> j) => MoneyCategory(
    id: j['id'] as String, name: j['name'] as String, type: j['type'] as String,
    iconCode: (j['iconCode'] as num).toInt(), colorValue: (j['colorValue'] as num).toInt());
}

List<MoneyCategory> defaultCategories() => [
  MoneyCategory(id:'salary',name:'Nómina',type:'income',iconCode:Icons.work_outline.codePoint,colorValue:0xFF72E0B2),
  MoneyCategory(id:'other_income',name:'Otros ingresos',type:'income',iconCode:Icons.payments_outlined.codePoint,colorValue:0xFF80CBC4),
  MoneyCategory(id:'food',name:'Alimentación',type:'expense',iconCode:Icons.restaurant.codePoint,colorValue:0xFFFFB74D),
  MoneyCategory(id:'transport',name:'Transporte',type:'expense',iconCode:Icons.directions_car.codePoint,colorValue:0xFF64B5F6),
  MoneyCategory(id:'home',name:'Hogar',type:'expense',iconCode:Icons.home_outlined.codePoint,colorValue:0xFFBA68C5),
  MoneyCategory(id:'shopping',name:'Compras',type:'expense',iconCode:Icons.shopping_bag_outlined.codePoint,colorValue:0xFFCE93D8),
  MoneyCategory(id:'leisure',name:'Ocio',type:'expense',iconCode:Icons.sports_esports_outlined.codePoint,colorValue:0xFFFFD54F),
  MoneyCategory(id:'health',name:'Salud',type:'expense',iconCode:Icons.medical_services_outlined.codePoint,colorValue:0xFFEF9A9A),
  MoneyCategory(id:'other_expense',name:'Otros gastos',type:'expense',iconCode:Icons.receipt_long_outlined.codePoint,colorValue:0xFFB0BEC5),
];

class Movement {
  Movement({required this.id, required this.name, required this.amount, required this.date, this.source = 'Manual', this.raw, this.pendingConfirmation = false, this.categoryId = '', this.currency = 'EUR'});
  final String id, name, source, categoryId, currency;
  final double amount;
  final DateTime date;
  final String? raw;
  final bool pendingConfirmation;
  Map<String, dynamic> toJson() => {'id':id,'name':name,'amount':amount,'date':date.toIso8601String(),'source':source,'raw':raw,'pendingConfirmation':pendingConfirmation,'categoryId':categoryId,'currency':currency};
  factory Movement.fromJson(Map<String, dynamic> j) => Movement(
    id:j['id'] as String, name:j['name'] as String, amount:(j['amount'] as num).toDouble(),
    date:DateTime.parse(j['date'] as String), source:(j['source'] as String?) ?? 'Manual',
    raw:j['raw'] as String?, pendingConfirmation:j['pendingConfirmation'] as bool? ?? false,
    categoryId:(j['categoryId'] as String?) ?? '', currency:(j['currency'] as String?) ?? 'EUR');
}

class MonetraApp extends StatelessWidget {
  const MonetraApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title:'MONETRA', debugShowCheckedModeBanner:false,
    theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:bg,
      colorScheme:const ColorScheme.dark(primary:mint,surface:panel),useMaterial3:true),
    home:const HomeScreen());
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _dataKey = 'monetra_movements_v1';
  static const _categoryKey = 'monetra_categories_v1';
  List<Movement> movements = [];
  List<MoneyCategory> categories = defaultCategories();
  int tab = 0;
  bool loading = true;
  late final AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  String? _queuedIncomingText;

  @override
  void initState() {
    super.initState();
    _appLinks = AppLinks();
    _linkSubscription = _appLinks.uriLinkStream.listen(_handleIncomingUri,onError:(Object _) {});
    _load().then((_) async {
      final queued = _queuedIncomingText;
      _queuedIncomingText = null;
      if (queued != null) await _importRuralviaNotification(queued);
      await _readInitialLink();
    });
  }

  @override
  void dispose() { _linkSubscription?.cancel(); super.dispose(); }

  Future<void> _readInitialLink() async {
    try { final uri = await _appLinks.getInitialLink(); if (uri != null) await _handleIncomingUri(uri); }
    catch (_) { _toast('No se pudo abrir el aviso recibido desde Atajos.'); }
  }

  Future<void> _handleIncomingUri(Uri uri) async {
    final valid = uri.scheme == 'monetra' && (uri.host == 'import' || uri.path == '/import');
    if (!valid) return;
    final text = uri.queryParameters['text']?.trim();
    if (text == null || text.isEmpty) { _toast('El enlace de Atajos no contiene el texto de la notificación.'); return; }
    if (loading) { _queuedIncomingText = text; return; }
    await _importRuralviaNotification(text);
  }

  String _defaultCategory(String type) => type == 'income' ? 'other_income' : 'other_expense';

  Future<void> _importRuralviaNotification(String notificationText) async {
    final safeText = BankSmsParser.sanitize(notificationText);
    final now = DateTime.now();
    if (movements.any((m) => m.source == 'Ruralvía' && m.raw == safeText && now.difference(m.date).inSeconds.abs() <= 120)) {
      _toast('Esta notificación de Ruralvía ya está registrada.'); return;
    }
    final parsed = BankSmsParser.parse(notificationText);
    if (parsed.amount == null || parsed.merchant.isEmpty) {
      _toast('He recibido el aviso, pero necesito revisar su formato para extraer bien el comercio y el importe.');
      await _edit(sms:notificationText); return;
    }
    final movement = Movement(id:DateTime.now().microsecondsSinceEpoch.toString(),
      name:parsed.merchant.toUpperCase(),amount:parsed.isIncome ? parsed.amount! : -parsed.amount!,
      date:now,source:'Ruralvía',raw:safeText,pendingConfirmation:false,
      categoryId:_defaultCategory(parsed.isIncome ? 'income' : 'expense'));
    setState(() { movements.add(movement); movements.sort((a,b) => b.date.compareTo(a.date)); });
    await _save(); _toast('Movimiento de Ruralvía registrado.');
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_dataKey);
      final list = raw == null ? <Movement>[] : (jsonDecode(raw) as List)
        .map((e) => Movement.fromJson(Map<String,dynamic>.from(e as Map))).toList();
      final rawCats = p.getString(_categoryKey);
      final loadedCats = rawCats == null ? defaultCategories() : (jsonDecode(rawCats) as List)
        .map((e) => MoneyCategory.fromJson(Map<String,dynamic>.from(e as Map))).toList();
      if (loadedCats.isEmpty) loadedCats.addAll(defaultCategories());
      // Corrige los iconos de las categorías integradas en instalaciones anteriores.
      // Se conservan sus nombres, tipos y colores; los iconos se pueden volver a personalizar después.
      final refreshedDefaults = {for (final c in defaultCategories()) c.id:c};
      for (var i = 0; i < loadedCats.length; i++) {
        final c = loadedCats[i];
        final fresh = refreshedDefaults[c.id];
        if (fresh != null) {
          loadedCats[i] = MoneyCategory(id:c.id,name:c.name,type:c.type,
            iconCode:fresh.iconCode,colorValue:c.colorValue);
        }
      }
      final validIds = loadedCats.map((c) => c.id).toSet();
      final migrated = list.map((m) {
        if (m.categoryId.isNotEmpty && validIds.contains(m.categoryId)) return m;
        return Movement(id:m.id,name:m.name,amount:m.amount,date:m.date,source:m.source,raw:m.raw,
          pendingConfirmation:m.pendingConfirmation,categoryId:_defaultCategory(m.amount >= 0 ? 'income' : 'expense'),currency:m.currency);
      }).toList()..sort((a,b) => b.date.compareTo(a.date));
      if (!mounted) return;
      setState(() { movements = migrated; categories = loadedCats; loading = false; });
      await _save();
    } catch (_) {
      if (mounted) setState(() => loading = false);
      _toast('No se pudieron cargar los datos guardados.');
    }
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_dataKey,jsonEncode(movements.map((e) => e.toJson()).toList()));
    await p.setString(_categoryKey,jsonEncode(categories.map((e) => e.toJson()).toList()));
  }

  bool _thisMonth(DateTime d) { final n = DateTime.now(); return d.year == n.year && d.month == n.month; }
  List<Movement> get thisMonth => movements.where((m) => _thisMonth(m.date) && !m.pendingConfirmation && m.currency == 'EUR').toList();
  double get income => thisMonth.where((m) => m.amount > 0).fold(0,(s,m) => s + m.amount);
  double get expenses => thisMonth.where((m) => m.amount < 0).fold(0,(s,m) => s + m.amount.abs());
  String money(double v) => v.toStringAsFixed(2).replaceAll('.',',') + ' €';
  String dateText(DateTime d) => d.day.toString().padLeft(2,'0') + '/' + d.month.toString().padLeft(2,'0') + '/' + d.year.toString();
  void _toast(String s) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s))); }
  MoneyCategory? _category(String id) { for (final c in categories) { if (c.id == id) return c; } return null; }

  Future<void> _edit({Movement? old,String? sms}) async {
    final parsed = sms == null ? null : BankSmsParser.parse(sms);
    final name = TextEditingController(text:old?.name ?? parsed?.merchant ?? '');
    final amount = TextEditingController(text:old == null ? (parsed?.amount?.toStringAsFixed(2) ?? '') : old.amount.abs().toStringAsFixed(2));
    bool isIncome = old != null ? old.amount > 0 : (parsed?.isIncome ?? false);
    DateTime date = old?.date ?? DateTime.now();
    String categoryId = old?.categoryId ?? _defaultCategory(isIncome ? 'income' : 'expense');
    final result = await showDialog<Movement>(context:context,builder:(ctx) => StatefulBuilder(builder:(ctx,refresh) {
      final choices = categories.where((c) => c.type == (isIncome ? 'income' : 'expense')).toList();
      if (!choices.any((c) => c.id == categoryId)) categoryId = _defaultCategory(isIncome ? 'income' : 'expense');
      return AlertDialog(backgroundColor:panel,title:Text(old == null ? 'Nuevo movimiento' : 'Editar movimiento'),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:Text('Gasto')),ButtonSegment(value:true,label:Text('Ingreso'))],
            selected:{isIncome},onSelectionChanged:(v) => refresh(() { isIncome=v.first; categoryId=_defaultCategory(isIncome ? 'income' : 'expense'); })),
          const SizedBox(height:12),
          TextField(controller:name,textCapitalization:TextCapitalization.characters,decoration:const InputDecoration(labelText:'Establecimiento o concepto')),
          const SizedBox(height:10),
          TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Importe',suffixText:'€')),
          const SizedBox(height:8),
          DropdownButtonFormField<String>(initialValue:choices.any((c) => c.id == categoryId) ? categoryId : choices.first.id,
            decoration:const InputDecoration(labelText:'Categoría'),
            items:choices.map((c) => DropdownMenuItem(value:c.id,child:Row(children:[Icon(c.icon,color:c.color,size:19),const SizedBox(width:9),Text(c.name)]))).toList(),
            onChanged:(v) { if (v != null) refresh(() => categoryId=v); }),
          ListTile(contentPadding:EdgeInsets.zero,title:const Text('Fecha'),subtitle:Text(dateText(date)),trailing:const Icon(Icons.calendar_month),
            onTap:() async { final d=await showDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime.now().add(const Duration(days:365))); if (d != null) refresh(() => date=DateTime(d.year,d.month,d.day,date.hour,date.minute)); }),
        ])),
        actions:[TextButton(onPressed:() => Navigator.pop(ctx),child:const Text('Cancelar')),
          FilledButton(onPressed:() {
            final a=double.tryParse(amount.text.trim().replaceAll(',','.'));
            if (name.text.trim().isEmpty || a == null || !a.isFinite || a <= 0) { _toast('Introduce un concepto y un importe válido.'); return; }
            Navigator.pop(ctx,Movement(id:old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
              name:name.text.trim().toUpperCase(),amount:isIncome ? a : -a,date:date,
              source:sms == null ? (old?.source ?? 'Manual') : 'Ruralvía',
              raw:sms == null ? old?.raw : BankSmsParser.sanitize(sms),pendingConfirmation:false,
              categoryId:categoryId,currency:old?.currency ?? 'EUR'));
          },child:const Text('Guardar'))]);
    }));
    name.dispose(); amount.dispose();
    if (result == null) return;
    setState(() { final i=movements.indexWhere((m) => m.id == result.id); if (i < 0) { movements.add(result); } else { movements[i]=result; } movements.sort((a,b) => b.date.compareTo(a.date)); });
    await _save();
  }

  Future<void> _delete(Movement m) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx) => AlertDialog(backgroundColor:panel,
      title:const Text('Eliminar movimiento'),content:Text('¿Eliminar ' + m.name + '?'),
      actions:[TextButton(onPressed:() => Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:() => Navigator.pop(ctx,true),child:const Text('Eliminar'))]));
    if (ok != true) return;
    setState(() => movements.removeWhere((x) => x.id == m.id)); await _save();
  }

  Future<void> _editCategory({MoneyCategory? old}) async {
    final name=TextEditingController(text:old?.name ?? '');
    String type=old?.type ?? 'expense';
    int iconCode=old?.iconCode ?? Icons.category_outlined.codePoint;
    int colorValue=old?.colorValue ?? mint.value;
    const icons=categoryIcons;
    const colors=[0xFF72E0B2,0xFF80CBC4,0xFF64B5F6,0xFFCE93D8,0xFFFFB74D,0xFFE6A18E,0xFFFFD54F,0xFF90A4AE,0xFF81C784,0xFF7986CB];
    await showDialog<void>(context:context,builder:(ctx) => StatefulBuilder(builder:(ctx,refresh) => AlertDialog(
      backgroundColor:panel,title:Text(old == null ? 'Nueva categoría' : 'Editar categoría'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'Nombre')),
        const SizedBox(height:14),const Text('Tipo'),
        SegmentedButton<String>(segments:const [ButtonSegment(value:'expense',label:Text('Gasto')),ButtonSegment(value:'income',label:Text('Ingreso'))],
          selected:{type},onSelectionChanged:(v) => refresh(() => type=v.first)),
        const SizedBox(height:16),const Text('Icono'),
        Wrap(spacing:8,runSpacing:8,children:icons.map((ic) => InkWell(onTap:() => refresh(() => iconCode=ic.codePoint),
          child:Container(width:40,height:40,decoration:BoxDecoration(color:iconCode == ic.codePoint ? mint.withValues(alpha:.2) : bg,borderRadius:BorderRadius.circular(10),border:Border.all(color:iconCode == ic.codePoint ? mint : Colors.white10)),
            child:Icon(ic,color:iconCode == ic.codePoint ? mint : muted,size:20)))).toList()),
        const SizedBox(height:16),const Text('Color'),
        Wrap(spacing:10,children:colors.map((c) => InkWell(onTap:() => refresh(() => colorValue=c),
          child:Container(width:28,height:28,decoration:BoxDecoration(color:Color(c),shape:BoxShape.circle,border:Border.all(color:colorValue == c ? Colors.white : Colors.transparent,width:3))))).toList()),
      ])),
      actions:[TextButton(onPressed:() => Navigator.pop(ctx),child:const Text('Cancelar')),
        FilledButton(onPressed:() {
          if (name.text.trim().isEmpty) { _toast('Escribe un nombre para la categoría.'); return; }
          final id=old?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
          final updated=MoneyCategory(id:id,name:name.text.trim(),type:type,iconCode:iconCode,colorValue:colorValue);
          setState(() {
            if (old == null) { categories.add(updated); }
            else {
              final index=categories.indexWhere((c) => c.id == old.id);
              categories[index]=updated;
              if (old.type != type) {
                final fallback=_defaultCategory(old.type);
                movements=movements.map((m) => m.categoryId == old.id
                  ? Movement(id:m.id,name:m.name,amount:m.amount,date:m.date,source:m.source,raw:m.raw,pendingConfirmation:m.pendingConfirmation,categoryId:fallback,currency:m.currency) : m).toList();
              }
            }
          });
          _save(); Navigator.pop(ctx);
        },child:const Text('Guardar'))])));
    name.dispose();
  }

  Future<void> _deleteCategory(MoneyCategory c) async {
    if (c.id == 'other_income' || c.id == 'other_expense') { _toast('Esta categoría predeterminada no se puede eliminar.'); return; }
    final fallback=_defaultCategory(c.type);
    final count=movements.where((m) => m.categoryId == c.id).length;
    final ok=await showDialog<bool>(context:context,builder:(ctx) => AlertDialog(backgroundColor:panel,
      title:const Text('Eliminar categoría'),content:Text(count == 0 ? '¿Eliminar ' + c.name + '?' : 'Hay ' + count.toString() + ' movimientos en ' + c.name + '. Se moverán a la categoría predeterminada.'),
      actions:[TextButton(onPressed:() => Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:() => Navigator.pop(ctx,true),child:const Text('Eliminar'))]));
    if (ok != true) return;
    setState(() {
      categories.removeWhere((x) => x.id == c.id);
      movements=movements.map((m) => m.categoryId == c.id
        ? Movement(id:m.id,name:m.name,amount:m.amount,date:m.date,source:m.source,raw:m.raw,pendingConfirmation:m.pendingConfirmation,categoryId:fallback,currency:m.currency) : m).toList();
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body:SafeArea(child:loading ? const Center(child:CircularProgressIndicator(color:mint)) :
      IndexedStack(index:tab,children:[_home(),_history(),_reports(),_categoryScreen()])),
    floatingActionButton:loading || tab == 3 ? null : FloatingActionButton(backgroundColor:mint,foregroundColor:bg,onPressed:() => _edit(),child:const Icon(Icons.add)),
    bottomNavigationBar:NavigationBar(backgroundColor:panel,selectedIndex:tab,indicatorColor:mint.withValues(alpha:.15),
      onDestinationSelected:(v) => setState(() => tab=v),destinations:const [
        NavigationDestination(icon:Icon(Icons.grid_view_rounded),label:'Inicio'),
        NavigationDestination(icon:Icon(Icons.receipt_long_rounded),label:'Movimientos'),
        NavigationDestination(icon:Icon(Icons.insights_rounded),label:'Informes'),
        NavigationDestination(icon:Icon(Icons.category_outlined),label:'Categorías')]));

  Widget _home() => ListView(padding:const EdgeInsets.all(20),children:[
    const Row(children:[Icon(Icons.account_balance_wallet_rounded,color:mint,size:34),SizedBox(width:12),
      Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('MONETRA',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800,letterSpacing:2)),
        Text('PERSONAL FINANCE · SMART MONEY',style:TextStyle(fontSize:8,color:muted,letterSpacing:1))])]),
    const SizedBox(height:28),const Text('RESUMEN DE ESTE MES',style:TextStyle(color:muted,fontSize:11,letterSpacing:2)),
    const SizedBox(height:12),Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(
      gradient:const LinearGradient(colors:[Color(0xFF1D3A35),Color(0xFF17252A)]),
      borderRadius:BorderRadius.circular(24),border:Border.all(color:mint.withValues(alpha:.2))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('BALANCE DEL MES',style:TextStyle(color:Color(0xFFB8D7CC),fontSize:10)),
        const SizedBox(height:8),Text(money(income-expenses),style:const TextStyle(fontSize:32,fontWeight:FontWeight.w800)),
        const SizedBox(height:20),Row(children:[Expanded(child:_metric('INGRESOS',money(income))),Expanded(child:_metric('GASTOS',money(expenses)))])])),
    const SizedBox(height:24),Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
      const Text('Movimientos recientes',style:TextStyle(fontSize:17,fontWeight:FontWeight.w700)),
      TextButton(onPressed:() => setState(() => tab=1),child:const Text('Ver todos'))]),
    if (thisMonth.isEmpty) _empty('Aún no hay movimientos este mes.') else ...thisMonth.take(5).map(_tile),
  ]);

  Widget _metric(String label,String value) => Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:const TextStyle(color:Color(0xFFB8D7CC),fontSize:9,letterSpacing:1)),
    const SizedBox(height:4),Text(value,style:const TextStyle(fontWeight:FontWeight.w700))]);

  Widget _tile(Movement m) {
    final cat=_category(m.categoryId);
    return Dismissible(key:ValueKey(m.id),direction:DismissDirection.endToStart,
      background:Container(alignment:Alignment.centerRight,padding:const EdgeInsets.only(right:18),margin:const EdgeInsets.only(bottom:9),
        decoration:BoxDecoration(color:Colors.red.shade900,borderRadius:BorderRadius.circular(16)),child:const Icon(Icons.delete_outline)),
      confirmDismiss:(_) async { await _delete(m); return false; },
      child:InkWell(onTap:() => _edit(old:m),onLongPress:() => _delete(m),
        child:Container(margin:const EdgeInsets.only(bottom:9),padding:const EdgeInsets.all(14),
          decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16)),
          child:Row(children:[
            Container(width:40,height:40,decoration:BoxDecoration(color:(cat?.color ?? muted).withValues(alpha:.13),borderRadius:BorderRadius.circular(12)),
              child:Icon(cat?.icon ?? (m.amount > 0 ? Icons.south_west : Icons.north_east),color:cat?.color ?? muted,size:20)),
            const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(m.name,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:13)),
              Text((cat?.name ?? 'Sin categoría') + ' · ' + dateText(m.date) + ' · ' + m.source,style:const TextStyle(color:muted,fontSize:10)),
              if (m.pendingConfirmation) const Text('PENDIENTE DE CONFIRMACIÓN',style:TextStyle(color:Color(0xFFE6B86A),fontSize:9,fontWeight:FontWeight.w700))])),
            Text((m.amount > 0 ? '+' : '−') + money(m.amount.abs()),style:TextStyle(fontWeight:FontWeight.w700,color:m.amount > 0 ? mint : Colors.white))
          ]))));
  }

  Widget _empty(String s) => Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(18)),
    child:Text(s,textAlign:TextAlign.center,style:const TextStyle(color:muted)));

  Widget _history() {
    final all=[...movements]..sort((a,b) => b.date.compareTo(a.date));
    return ListView(padding:const EdgeInsets.all(20),children:[
      const Text('Movimientos',style:TextStyle(fontSize:27,fontWeight:FontWeight.w800)),
      const SizedBox(height:5),const Text('Tus ingresos y gastos, operación por operación.',style:TextStyle(color:muted)),
      const SizedBox(height:18),Text('HISTORIAL · ' + all.length.toString() + ' MOVIMIENTOS',style:const TextStyle(color:muted,fontSize:10,letterSpacing:1.5)),
      const SizedBox(height:12),if (all.isEmpty) _empty('Los movimientos que añadas o importes aparecerán aquí.') else ...all.map(_tile)]);
  }

  Widget _reports() {
    final list=thisMonth;
    final byCategory=<String,double>{};
    for (final m in list.where((x) => x.amount < 0)) { byCategory[m.categoryId]=(byCategory[m.categoryId] ?? 0)+m.amount.abs(); }
    final sorted=byCategory.entries.toList()..sort((a,b) => b.value.compareTo(a.value));
    final maxValue=sorted.isEmpty ? 1.0 : sorted.first.value;
    return ListView(padding:const EdgeInsets.all(20),children:[
      const Text('Informes',style:TextStyle(fontSize:27,fontWeight:FontWeight.w800)),
      const SizedBox(height:5),const Text('Análisis de tus gastos de este mes.',style:TextStyle(color:muted)),
      const SizedBox(height:20),Row(children:[
        Expanded(child:_reportMetric('INGRESOS',income,mint)),const SizedBox(width:10),Expanded(child:_reportMetric('GASTOS',expenses,coral))]),
      const SizedBox(height:24),const Text('GASTOS POR CATEGORÍA',style:TextStyle(color:muted,fontSize:10,letterSpacing:1.5)),
      const SizedBox(height:12),if (sorted.isEmpty) _empty('Todavía no hay gastos para analizar.') else ...sorted.map((entry) {
        final c=_category(entry.key); final value=entry.value;
        return Padding(padding:const EdgeInsets.only(bottom:16),child:Column(children:[
          Row(children:[Icon(c?.icon ?? Icons.category,color:c?.color ?? muted,size:18),const SizedBox(width:9),
            Expanded(child:Text(c?.name ?? 'Sin categoría',style:const TextStyle(fontWeight:FontWeight.w600))),
            Text(money(value),style:const TextStyle(fontWeight:FontWeight.w700))]),
          const SizedBox(height:8),ClipRRect(borderRadius:BorderRadius.circular(8),child:LinearProgressIndicator(value:value/maxValue,minHeight:8,backgroundColor:panel,color:c?.color ?? mint))
        ]));
      }),
      const SizedBox(height:8),const Text('El informe actual agrupa los movimientos en euros del mes en curso.',style:TextStyle(color:muted,fontSize:11))
    ]);
  }

  Widget _reportMetric(String label,double value,Color color) => Container(padding:const EdgeInsets.all(16),
    decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(18)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(label,style:const TextStyle(color:muted,fontSize:10,letterSpacing:1)),
      const SizedBox(height:8),Text(money(value),style:TextStyle(color:color,fontSize:20,fontWeight:FontWeight.w800))]));

  Widget _categoryScreen() {
    final incomeCats=categories.where((c) => c.type == 'income').toList();
    final expenseCats=categories.where((c) => c.type == 'expense').toList();
    Widget section(String title,List<MoneyCategory> items) => Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(title,style:const TextStyle(color:muted,fontSize:10,letterSpacing:1.5)),
      const SizedBox(height:10),...items.map((c) => Container(margin:const EdgeInsets.only(bottom:8),padding:const EdgeInsets.symmetric(horizontal:13,vertical:10),
        decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(14)),
        child:Row(children:[Container(width:38,height:38,decoration:BoxDecoration(color:c.color.withValues(alpha:.14),borderRadius:BorderRadius.circular(11)),child:Icon(c.icon,color:c.color)),
          const SizedBox(width:12),Expanded(child:Text(c.name,style:const TextStyle(fontWeight:FontWeight.w600))),
          IconButton(onPressed:() => _editCategory(old:c),icon:const Icon(Icons.edit_outlined,color:muted,size:20)),
          IconButton(onPressed:() => _deleteCategory(c),icon:const Icon(Icons.delete_outline,color:coral,size:20))])))]);
    return ListView(padding:const EdgeInsets.all(20),children:[
      Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
        const Text('Categorías',style:TextStyle(fontSize:27,fontWeight:FontWeight.w800)),
        FilledButton.icon(onPressed:() => _editCategory(),icon:const Icon(Icons.add,size:18),label:const Text('Añadir'))]),
      const SizedBox(height:6),const Text('Personaliza nombres, iconos, colores y tipo.',style:TextStyle(color:muted)),
      const SizedBox(height:22),section('INGRESOS',incomeCats),const SizedBox(height:22),section('GASTOS',expenseCats)
    ]);
  }
}
