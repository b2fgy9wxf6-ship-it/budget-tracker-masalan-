import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

const navy = Color(0xFF0B2E59);
const blue = Color(0xFF1769AA);
const pale = Color(0xFFEAF3FC);
const pinKey = 'masalan_pin_hash_v1';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const MasalanApp());
}

class BudgetDb {
  static Database? _db;
  static Future<Database> get db async {
    if (_db != null) return _db!;
    final base = await getDatabasesPath();
    _db = await openDatabase(p.join(base, 'masalan_budget.db'), version: 1,
      onCreate: (d, _) async {
        await d.execute('''CREATE TABLE entries(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kind TEXT NOT NULL, title TEXT NOT NULL, amount REAL NOT NULL,
          created_at TEXT NOT NULL)''');
        await d.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        await d.insert('settings', {'key':'debt_balance','value':'0'});
      });
    return _db!;
  }

  static Future<List<Map<String, Object?>>> entries() async =>
      (await db).query('entries', orderBy: 'created_at DESC');

  static Future<void> add(String kind, String title, double amount) async {
    final d = await db;
    await d.insert('entries', {'kind':kind,'title':title,'amount':amount,
      'created_at':DateTime.now().toIso8601String()});
  }

  static Future<double> debt() async {
    final rows = await (await db).query('settings', where:'key=?', whereArgs:['debt_balance']);
    return double.tryParse(rows.isEmpty ? '0' : (rows.first['value'] as String)) ?? 0;
  }

  static Future<void> setDebt(double amount) async => (await db).insert('settings',
      {'key':'debt_balance','value':amount.toStringAsFixed(2)}, conflictAlgorithm: ConflictAlgorithm.replace);
}

class MasalanApp extends StatelessWidget {
  const MasalanApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Masalan Family Budget Tracker', debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: blue), scaffoldBackgroundColor: const Color(0xFFF5F8FC), useMaterial3: true),
    home: const PinGate(),
  );
}

class PinGate extends StatefulWidget { const PinGate({super.key}); @override State<PinGate> createState()=>_PinGateState(); }
class _PinGateState extends State<PinGate> {
  final storage = const FlutterSecureStorage();
  final controller = TextEditingController();
  String? saved; bool loading=true; bool reveal=false; String error='';
  String hash(String value)=>sha256.convert(utf8.encode(value)).toString();
  @override void initState(){super.initState(); _load();}
  Future<void> _load() async { saved=await storage.read(key:pinKey); if(mounted)setState(()=>loading=false); }
  Future<void> _submit() async {
    final value=controller.text.trim();
    if(value.length<4 || value.length>6 || int.tryParse(value)==null){setState(()=>error='Enter a 4–6 digit PIN.');return;}
    if(saved==null){await storage.write(key:pinKey,value:hash(value)); _open(); return;}
    if(hash(value)==saved){_open();} else {setState(()=>error='Incorrect PIN. Try again.'); controller.clear();}
  }
  void _open(){Navigator.of(context).pushReplacement(MaterialPageRoute(builder:(_)=>const HomePage()));}
  @override Widget build(BuildContext context){
    if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));
    final setup=saved==null;
    return Scaffold(body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:420),child:Padding(padding:const EdgeInsets.all(28),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const CircleAvatar(radius:38,backgroundColor:navy,child:Icon(Icons.account_balance_wallet,color:Colors.white,size:36)),
      const SizedBox(height:18),const Text('Masalan Family Budget Tracker',textAlign:TextAlign.center,style:TextStyle(fontSize:22,fontWeight:FontWeight.bold,color:navy)),
      const SizedBox(height:8),Text(setup?'Create a 4–6 digit PIN to protect your budget.':'Enter your PIN to open your budget.',textAlign:TextAlign.center),
      const SizedBox(height:22),TextField(controller:controller,keyboardType:TextInputType.number,obscureText:!reveal,maxLength:6,inputFormatters:[FilteringTextInputFormatter.digitsOnly],decoration:InputDecoration(labelText:'PIN',errorText:error.isEmpty?null:error,border:const OutlineInputBorder(),suffixIcon:IconButton(icon:Icon(reveal?Icons.visibility_off:Icons.visibility),onPressed:()=>setState(()=>reveal=!reveal)))),
      const SizedBox(height:12),SizedBox(width:double.infinity,child:FilledButton(onPressed:_submit,child:Text(setup?'Create PIN':'Unlock'))),
      if(setup) const Padding(padding:EdgeInsets.only(top:12),child:Text('Keep your PIN somewhere safe. It protects access to this app.',textAlign:TextAlign.center,style:TextStyle(fontSize:12,color:Colors.black54)))
    ])))));
  }
}

class HomePage extends StatefulWidget { const HomePage({super.key}); @override State<HomePage> createState()=>_HomePageState(); }
class _HomePageState extends State<HomePage> {
  int tab=0; List<Map<String,Object?>> rows=[]; double debt=0; bool busy=true;
  @override void initState(){super.initState(); refresh();}
  Future<void> refresh() async {final e=await BudgetDb.entries();final d=await BudgetDb.debt();if(mounted)setState((){rows=e;debt=d;busy=false;});}
  double sum(String kind)=>rows.where((r)=>r['kind']==kind).fold(0.0,(a,r)=>a+(r['amount'] as num).toDouble());
  double get income=>sum('income'); double get expenses=>sum('expense'); double get savings=>sum('saving'); double get repayments=>sum('debt');
  Future<void> addEntry(String kind) async {final ok=await showDialog<bool>(context:context,builder:(_)=>EntryDialog(kind:kind));if(ok==true)refresh();}
  Future<void> setOpeningDebt() async {final c=TextEditingController(text:debt.toStringAsFixed(2));final result=await showDialog<double>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Set outstanding debt'),content:TextField(controller:c,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(prefixText:'K ',labelText:'Current debt balance')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:(){final v=double.tryParse(c.text);if(v!=null&&v>=0)Navigator.pop(ctx,v);},child:const Text('Save'))]));if(result!=null){await BudgetDb.setDebt(result);refresh();}}
  Future<void> repay() async {if(debt<=0){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Set your outstanding debt first.')));return;}final amount=debt<100?debt:100.0;await BudgetDb.add('debt','Fortnightly debt repayment',amount);await BudgetDb.setDebt(debt-amount);refresh();}
  Future<void> changePin() async {final c=TextEditingController();final v=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Change PIN'),content:TextField(controller:c,keyboardType:TextInputType.number,obscureText:true,maxLength:6,inputFormatters:[FilteringTextInputFormatter.digitsOnly],decoration:const InputDecoration(labelText:'New 4–6 digit PIN')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text),child:const Text('Save'))]));if(v!=null&&v.length>=4&&v.length<=6){await const FlutterSecureStorage().write(key:pinKey,value:sha256.convert(utf8.encode(v)).toString());ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('PIN updated.')));}}
  @override Widget build(BuildContext context){
    final titles=['Overview','Income','Expenses','Savings','Debt'];
    return Scaffold(appBar:AppBar(backgroundColor:navy,foregroundColor:Colors.white,title:Text(titles[tab]),actions:[PopupMenuButton<String>(onSelected:(v){if(v=='pin')changePin();},itemBuilder:(_)=>const [PopupMenuItem(value:'pin',child:Text('Change PIN'))])]),
      body:busy?const Center(child:CircularProgressIndicator()):RefreshIndicator(onRefresh:refresh,child:IndexedStack(index:tab,children:[_dashboard(),_list('income'),_list('expense'),_list('saving'),_debt()])),
      floatingActionButton:tab>0&&tab<4?FloatingActionButton.extended(onPressed:()=>addEntry(['','income','expense','saving'][tab]),icon:const Icon(Icons.add),label:const Text('Add record')):null,
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const [NavigationDestination(icon:Icon(Icons.dashboard_outlined),selectedIcon:Icon(Icons.dashboard),label:'Home'),NavigationDestination(icon:Icon(Icons.add_circle_outline),label:'Income'),NavigationDestination(icon:Icon(Icons.shopping_cart_outlined),label:'Expenses'),NavigationDestination(icon:Icon(Icons.savings_outlined),label:'Savings'),NavigationDestination(icon:Icon(Icons.credit_card_outlined),label:'Debt')]),
    );
  }
  Widget _dashboard()=>ListView(padding:const EdgeInsets.all(16),children:[
    Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:navy,borderRadius:BorderRadius.circular(20)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('AVAILABLE BALANCE',style:TextStyle(color:Colors.white70,fontWeight:FontWeight.w600)),const SizedBox(height:8),Text('K ${(income-expenses-savings-repayments).toStringAsFixed(2)}',style:const TextStyle(color:Colors.white,fontSize:32,fontWeight:FontWeight.bold)),const SizedBox(height:4),const Text('Income minus expenses, savings and debt repayments',style:TextStyle(color:Colors.white70,fontSize:12))]),),
    const SizedBox(height:14),GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:2,childAspectRatio:1.55,crossAxisSpacing:12,mainAxisSpacing:12,children:[_metric('Total income',income,Icons.trending_up,Colors.green),_metric('Expenses',expenses,Icons.receipt_long,Colors.deepOrange),_metric('Savings deposits',savings,Icons.savings,blue),_metric('Outstanding debt',debt,Icons.credit_card,Colors.purple)]),
    const SizedBox(height:20),const Text('Recent activity',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const SizedBox(height:8),
    if(rows.isEmpty)const Card(child:Padding(padding:EdgeInsets.all(20),child:Text('No budget records yet. Add your first income, expense or savings entry.'))),
    ...rows.take(6).map((r)=>Card(child:ListTile(leading:CircleAvatar(backgroundColor:pale,child:Icon(_icon(r['kind'] as String),color:blue)),title:Text(r['title'] as String),subtitle:Text((r['created_at'] as String).substring(0,10)),trailing:Text('K ${(r['amount'] as num).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.bold))))),
  ]);
  Widget _metric(String label,double amount,IconData icon,Color color)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Icon(icon,color:color),Text(label,style:const TextStyle(color:Colors.black54,fontSize:12)),FittedBox(child:Text('K ${amount.toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18)))])));
  IconData _icon(String kind)=>switch(kind){'income'=>Icons.trending_up,'expense'=>Icons.shopping_bag,'saving'=>Icons.savings,_=>Icons.payments};
  Widget _list(String kind){final list=rows.where((r)=>r['kind']==kind).toList();return ListView(padding:const EdgeInsets.all(16),children:[Text('Total: K ${sum(kind).toStringAsFixed(2)}',style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold,color:navy)),const SizedBox(height:12),if(list.isEmpty)const Card(child:Padding(padding:EdgeInsets.all(20),child:Text('No records yet. Tap Add record to begin.'))),...list.map((r)=>Card(child:ListTile(leading:Icon(_icon(kind),color:blue),title:Text(r['title'] as String),subtitle:Text((r['created_at'] as String).substring(0,10)),trailing:Text('K ${(r['amount'] as num).toStringAsFixed(2)}'))))]);}
  Widget _debt()=>ListView(padding:const EdgeInsets.all(16),children:[Card(color:navy,child:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('OUTSTANDING DEBT',style:TextStyle(color:Colors.white70)),const SizedBox(height:8),Text('K ${debt.toStringAsFixed(2)}',style:const TextStyle(color:Colors.white,fontSize:30,fontWeight:FontWeight.bold)),const SizedBox(height:6),const Text('Planned repayment: K100 per fortnight',style:TextStyle(color:Colors.white70))]))),const SizedBox(height:12),FilledButton.icon(onPressed:setOpeningDebt,icon:const Icon(Icons.edit),label:const Text('Set / update debt balance')),const SizedBox(height:8),FilledButton.icon(onPressed:repay,icon:const Icon(Icons.payments),label:const Text('Record K100 fortnightly repayment')),const SizedBox(height:8),const Text('Repayments are recorded when you tap the button. The app does not transfer money or automatically deduct funds.',style:TextStyle(color:Colors.black54,fontSize:12)),const SizedBox(height:20),const Text('Repayment history',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18)),...rows.where((r)=>r['kind']=='debt').map((r)=>Card(child:ListTile(leading:const Icon(Icons.check_circle,color:Colors.green),title:Text(r['title'] as String),subtitle:Text((r['created_at'] as String).substring(0,10)),trailing:Text('K ${(r['amount'] as num).toStringAsFixed(2)}'))))]);
}

class EntryDialog extends StatefulWidget {final String kind;const EntryDialog({super.key,required this.kind});@override State<EntryDialog> createState()=>_EntryDialogState();}
class _EntryDialogState extends State<EntryDialog>{final title=TextEditingController();final amount=TextEditingController();String get heading=>switch(widget.kind){'income'=>'Add income','expense'=>'Add expense',_=>'Add savings'};Future<void> save()async{final a=double.tryParse(amount.text);if(title.text.trim().isEmpty||a==null||a<=0)return;await BudgetDb.add(widget.kind,title.text.trim(),a);if(mounted)Navigator.pop(context,true);}
@override Widget build(BuildContext context)=>AlertDialog(title:Text(heading),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:title,decoration:const InputDecoration(labelText:'Description',hintText:'e.g. Salary, groceries')),TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),inputFormatters:[FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],decoration:const InputDecoration(labelText:'Amount',prefixText:'K '))]),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),FilledButton(onPressed:save,child:const Text('Save'))]);}
