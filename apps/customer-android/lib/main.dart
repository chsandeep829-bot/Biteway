import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const BitewayApp());
}

class BitewayApp extends StatelessWidget {
  const BitewayApp({super.key});
  static const orange = Color(0xFFFF5B45);
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Biteway', debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF171923),
      colorScheme: ColorScheme.fromSeed(seedColor: orange, brightness: Brightness.dark), useMaterial3: true, splashFactory: InkRipple.splashFactory, splashColor: Color(0xFFFF5B45).withOpacity(.24), highlightColor: Color(0xFFFF5B45).withOpacity(.10)),
    home: const CustomerHomePage(),
  );
}


class PremiumHero extends StatelessWidget {
  final Color accent;
  final IconData icon;
  final String title;
  final String subtitle;
  const PremiumHero({super.key,required this.accent,required this.icon,required this.title,required this.subtitle});
  @override Widget build(BuildContext context)=>Container(
    height:154, margin:const EdgeInsets.only(bottom:18),
    decoration:BoxDecoration(
      borderRadius:BorderRadius.circular(26),
      gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[accent.withOpacity(.30),const Color(0xFF202735),const Color(0xFF151B27)]),
      border:Border.all(color:accent.withOpacity(.35)),
      boxShadow:[BoxShadow(color:accent.withOpacity(.16),blurRadius:26,offset:const Offset(0,12)),const BoxShadow(color:Colors.black38,blurRadius:12,offset:Offset(0,8))],
    ),
    child:Stack(children:[
      Positioned(right:-18,top:-28,child:Container(width:138,height:138,decoration:BoxDecoration(shape:BoxShape.circle,color:accent.withOpacity(.10),boxShadow:[BoxShadow(color:accent.withOpacity(.12),blurRadius:28,spreadRadius:8)]))),
      Positioned(right:20,top:20,child:Icon(Icons.circle,size:13,color:accent.withOpacity(.35))),
      Positioned(right:54,bottom:18,child:Icon(Icons.circle,size:8,color:Colors.white.withOpacity(.30))),
      Padding(padding:const EdgeInsets.all(20),child:Row(children:[
        Container(width:92,height:104,decoration:BoxDecoration(borderRadius:BorderRadius.circular(24),gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[accent,accent.withOpacity(.55)]),boxShadow:[BoxShadow(color:accent.withOpacity(.42),blurRadius:20,offset:const Offset(0,10)),const BoxShadow(color:Colors.black45,blurRadius:8,offset:Offset(0,7))],border:Border.all(color:Colors.white.withOpacity(.28))),
          child:Stack(alignment:Alignment.center,children:[Positioned(top:12,right:12,child:Icon(Icons.auto_awesome,size:15,color:Colors.white.withOpacity(.8))),Icon(icon,size:54,color:Colors.white),Positioned(bottom:8,child:Container(width:40,height:4,decoration:BoxDecoration(color:Colors.white.withOpacity(.35),borderRadius:BorderRadius.circular(8))))])),
        const SizedBox(width:18),Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(title,style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900,height:1.12)),
          const SizedBox(height:7),Text(subtitle,style:TextStyle(fontSize:12,color:Colors.white.withOpacity(.72),height:1.25))
        ]))
      ]))
    ])
  );
}

class CustomerHomePage extends StatefulWidget {
  const CustomerHomePage({super.key});
  @override
  State<CustomerHomePage> createState() => _CustomerHomePageState();
}

class _CustomerHomePageState extends State<CustomerHomePage> {
  static const api = 'https://customer.s-d.us.ci/api/v1';
  static const firebaseKey = 'AIzaSyCtkO64XulVwFHZpJvhFV2j3yl-mvufkU';
  static const storage = FlutterSecureStorage();
  String? token, email, selectedRestaurant;
  String notice = '';
  bool loading = false, verified = false;
  List restaurants = [], categories = [], orders = [], addresses = [];
  final Map<String, Map<String, dynamic>> cart = {};
  final search = TextEditingController(), pin = TextEditingController();
  final recipient = TextEditingController(), phone = TextEditingController(), line = TextEditingController(), city = TextEditingController(), state = TextEditingController(text: 'Andhra Pradesh');

  Future<Map<String,dynamic>> request(String path, {String method='GET', Map<String,dynamic>? body, bool auth=true}) async {
    final headers = <String,String>{'Content-Type':'application/json'};
    if (auth && token != null) headers['Authorization'] = 'Bearer $token';
    final uri = Uri.parse('$api$path');
    final response = await (method == 'GET'
      ? http.get(uri, headers: headers)
      : method == 'DELETE' ? http.delete(uri, headers: headers)
      : http.post(uri, headers: headers, body: jsonEncode(body ?? {})));
    final data = jsonDecode(response.body) as Map<String,dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) throw Exception(data['error'] ?? 'Request failed');
    return data;
  }

  @override
  void initState() { super.initState(); _restore(); }
  Future<void> _restore() async {
    final saved = await storage.read(key:'biteway_id_token');
    if (saved != null) { token=saved; try { await request('/auth/me'); verified=true; await loadAccount(); await loadRestaurants(); } catch (_) { token=null; verified=false; await storage.delete(key:'biteway_id_token'); } if(mounted)setState((){}); }
  }
  Future<void> loadRestaurants() async {
    setState(()=>loading=true);
    try { final q=search.text.trim(); final p=pin.text.trim(); final params=<String,String>{'limit':'40'}; if(q.isNotEmpty)params['q']=q; if(RegExp(r'^\d{6}$').hasMatch(p))params['postalCode']=p; else if(p.isNotEmpty)params['city']=p;
      final r=await http.get(Uri.parse('$api/restaurants').replace(queryParameters:params),headers:{'Authorization':'Bearer $token'});
      if(r.statusCode!=200)throw Exception('Restaurant service unavailable');
      final d=jsonDecode(r.body); if(mounted)setState(()=>restaurants=d['items']??[]);
    } catch(e){if(mounted)setState(()=>notice=e.toString());} finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> authenticate({required bool register, required String emailValue, required String password}) async {
    final endpoint=register?'accounts:signUp':'accounts:signInWithPassword';
    final uri = Uri.https('identitytoolkit.googleapis.com', '/v1/$endpoint', {'key': firebaseKey.trim()});
    final r=await http.post(uri,
      headers:{'Content-Type':'application/json'},body:jsonEncode({'email':emailValue,'password':password,'returnSecureToken':true})).timeout(const Duration(seconds:25));
    final d=jsonDecode(r.body) as Map<String,dynamic>;
    if(r.statusCode!=200)throw Exception(d['error']?['message']??'Firebase sign-in failed');
    token=d['idToken']; email=emailValue; await storage.write(key:'biteway_id_token',value:token);
    if(register){verified=false;await request('/auth/email/verification',method:'POST');setState(()=>notice='Account created. Check your email for the Biteway verification link, then sign in.');}
    else {try{await request('/auth/firebase/session',method:'POST',body:{'idToken':token});verified=true;await loadAccount();await loadRestaurants();}catch(_){verified=false;await request('/auth/email/verification',method:'POST');setState(()=>notice='Verify your email, then sign in again.');}}
    if(mounted)setState((){});
  }
  Future<void> sendPasswordReset(String address) async {
    if(address.trim().isEmpty) throw Exception('Enter your email address first.');
    final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/accounts:sendOobCode',{'key':firebaseKey.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'requestType':'PASSWORD_RESET','email':address.trim()})).timeout(const Duration(seconds:25));
    if(r.statusCode!=200){final d=jsonDecode(r.body);throw Exception(d['error']?['message']??'Could not send reset link');}
    if(mounted)setState(()=>notice='If this email is registered, a password reset link has been sent.');
  }
  Future<void> signInWithGoogle() async {
    final account = await GoogleSignIn().signIn();
    if (account == null) return;
    final googleAuth = await account.authentication;
    final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
    final result = await FirebaseAuth.instance.signInWithCredential(credential);
    token = await result.user?.getIdToken();
    if (token == null) throw Exception('Google sign-in did not return a Firebase ID token.');
    email = result.user?.email;
    await storage.write(key: 'biteway_id_token', value: token);
    await request('/auth/firebase/session', method: 'POST', body: {'idToken': token});
    verified = true;
    await loadAccount();
    await loadRestaurants();
    if (mounted) setState(() {});
  }

  Future<void> loadAccount() async {
    final a=await request('/addresses'),o=await request('/orders');
    addresses=a['items']??[];orders=o['items']??[];
  }
  Future<void> openMenu(Map restaurant) async {
    try {final r=await http.get(Uri.parse('$api/restaurants/${restaurant['id']}/menu'),headers:{'Authorization':'Bearer $token'});final d=jsonDecode(r.body);if(r.statusCode!=200)throw Exception(d['error']??'Menu unavailable');
      setState(()=>selectedRestaurant=restaurant['id']);
      if(!mounted)return;
      showModalBottomSheet(context:context,isScrollControlled:true,backgroundColor:const Color(0xFF191919),builder:(ctx)=>SafeArea(child:DraggableScrollableSheet(expand:false,initialChildSize:.85,builder:(ctx,scroll)=>ListView(controller:scroll,padding:const EdgeInsets.all(20),children:[
        Text(restaurant['name'],style:const TextStyle(fontSize:25,fontWeight:FontWeight.bold)),const SizedBox(height:12),
        for(final cat in (d['categories'] as List)) ...[
          Text(cat['name'],style:const TextStyle(color:BitewayApp.orange,fontSize:19,fontWeight:FontWeight.bold)),
          for(final item in (cat['items'] as List)) ListTile(title:Text(item['name']),subtitle:Text('₹${(item['pricePaise']/100).toStringAsFixed(2)}'),trailing:IconButton(icon:const Icon(Icons.add_circle,color:BitewayApp.orange),onPressed:(){setState((){final id=item['id'];cart[id]={'item':item,'quantity':(cart[id]?['quantity']??0)+1};});Navigator.pop(ctx);}))
        ]
      ]))));
    }catch(e){setState(()=>notice=e.toString());}
  }
  int get subtotal => cart.values.fold(0,(s,x)=>s+(x['item']['pricePaise'] as int)*(x['quantity'] as int));
  Future<void> saveAddress() async {
    final d=await request('/addresses',method:'POST',body:{'recipientName':recipient.text,'phone':phone.text,'addressLine':line.text,'city':city.text,'state':state.text,'postalCode':pin.text,'label':'Home'});
    addresses=[d,...addresses];setState(()=>notice='Address saved.');
  }
  Future<void> placeOrder() async {
    if(token==null)throw Exception('Sign in before placing an order.');
    if(addresses.isEmpty)throw Exception('Add a delivery address first.');
    if(selectedRestaurant==null)throw Exception('Choose items from one restaurant.');
    final d=await request('/orders',method:'POST',body:{'addressId':addresses.first['id'],'paymentMethod':'cash_on_delivery','items':cart.entries.map((e)=>{'menuItemId':e.key,'quantity':e.value['quantity']}).toList()});
    cart.clear();orders=[d['order'],...orders];setState(()=>notice='Order #${d['order']['orderNumber']} placed successfully.');
  }
  void showAuth() {
    final e=TextEditingController(),p=TextEditingController();bool register=false,showPassword=false;
    showDialog(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(title:Text(register?'Create your Biteway account':'Welcome back'),content:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:e,keyboardType:TextInputType.emailAddress,autofillHints:const [AutofillHints.email],decoration:const InputDecoration(labelText:'Email address',prefixIcon:Icon(Icons.email_outlined),border:OutlineInputBorder())),
      const SizedBox(height:10),TextField(controller:p,autofillHints:const [AutofillHints.password],obscureText:!showPassword,decoration:InputDecoration(labelText:'Password',prefixIcon:const Icon(Icons.lock_outline),border:const OutlineInputBorder(),suffixIcon:IconButton(onPressed:()=>refresh(()=>showPassword=!showPassword),icon:Icon(showPassword?Icons.visibility_off:Icons.visibility)))),
      OutlinedButton.icon(onPressed:()async{try{await signInWithGoogle();if(ctx.mounted)Navigator.pop(ctx);}catch(err){setState(()=>notice=err.toString());}},icon:const Icon(Icons.g_mobiledata),label:const Text('Continue with Google')),
      TextButton(onPressed:()=>refresh(()=>register=!register),child:Text(register?'Already registered? Sign in':'Create account')),
      if(!register)TextButton(onPressed:()async{try{await sendPasswordReset(e.text);if(ctx.mounted)Navigator.pop(ctx);}catch(err){setState(()=>notice=err.toString());}},child:const Text('Forgot password?')),
    ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()async{try{await authenticate(register:register,emailValue:e.text.trim(),password:p.text);if(ctx.mounted)Navigator.pop(ctx);}catch(err){setState(()=>notice=err.toString());}},child:const Text('Continue'))])));
  }
  void showCheckout() {
    showModalBottomSheet(context:context,isScrollControlled:true,builder:(ctx)=>Padding(padding:EdgeInsets.fromLTRB(20,20,20,MediaQuery.of(ctx).viewInsets.bottom+20),child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Cart · ₹${(subtotal/100).toStringAsFixed(2)}',style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
      for(final e in cart.entries) ListTile(title:Text(e.value['item']['name']),subtitle:Text('Qty: ${e.value['quantity']}')),
      const Divider(),const Text('Delivery address',style:TextStyle(fontWeight:FontWeight.bold)),
      if(addresses.isEmpty)...[
        TextField(controller:recipient,decoration:const InputDecoration(labelText:'Recipient name')),
        TextField(controller:phone,decoration:const InputDecoration(labelText:'Phone number'),keyboardType:TextInputType.phone),
        TextField(controller:line,decoration:const InputDecoration(labelText:'Address')),
        TextField(controller:city,decoration:const InputDecoration(labelText:'City')),
        TextField(controller:state,decoration:const InputDecoration(labelText:'State')),
        TextField(controller:pin,decoration:const InputDecoration(labelText:'6-digit PIN'),keyboardType:TextInputType.number),
        FilledButton(onPressed:()async{try{await saveAddress();if(ctx.mounted)Navigator.pop(ctx);}catch(e){setState(()=>notice=e.toString());}},child:const Text('Save address')),
      ]else Text('${addresses.first['addressLine']}, ${addresses.first['city']} · ${addresses.first['postalCode']}'),
      const SizedBox(height:12),const Text('Payment: Cash on delivery'),
      FilledButton(onPressed:()async{try{await placeOrder();if(ctx.mounted)Navigator.pop(ctx);}catch(e){setState(()=>notice=e.toString());}},child:const Text('Place order')),
    ]))));
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(title:const Text('BITEWAY',style:TextStyle(color:BitewayApp.orange,fontWeight:FontWeight.w900,letterSpacing:2)),actions:[if(token==null)IconButton(onPressed:showAuth,icon:const Icon(Icons.person_outline))else IconButton(onPressed:()async{token=null;verified=false;email=null;await storage.delete(key:'biteway_id_token');setState((){});},icon:const Icon(Icons.logout))]),
    body:!verified?Center(child:SingleChildScrollView(child:Padding(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:460),child:Card(color:const Color(0xFF222735),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(26),side:const BorderSide(color:Color(0xFF343434))),child:Padding(padding:const EdgeInsets.all(26),child:Column(mainAxisSize:MainAxisSize.min,children:[const PremiumHero(accent:Color(0xFFFF5B45),icon:Icons.ramen_dining_rounded,title:'Welcome to Biteway',subtitle:'Discover your next favourite meal.'),const SizedBox(height:18),const Text('A delicious day starts here.',textAlign:TextAlign.center,style:TextStyle(fontSize:27,fontWeight:FontWeight.bold)),const SizedBox(height:8),const Text('Discover local favourites and enjoy every bite.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white60)),const SizedBox(height:22),if(notice.isNotEmpty)Text(notice,textAlign:TextAlign.center,style:const TextStyle(color:BitewayApp.orange)),SizedBox(width:double.infinity,child:FilledButton(onPressed:showAuth,child:const Text('Sign in or create account')))]))))))):ListView(padding:const EdgeInsets.all(18),children:[
      const PremiumHero(accent:Color(0xFFFF5B45),icon:Icons.ramen_dining_rounded,title:'Made fresh. Delivered happy.',subtitle:'A little joy in every bite.'),const Text('Good food. Good mood.',style:TextStyle(fontSize:28,fontWeight:FontWeight.bold)),const SizedBox(height:6),Text(email??'Discover meals around your delivery location.',style:const TextStyle(color:Colors.white60)),
      if(notice.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(notice,style:const TextStyle(color:BitewayApp.orange))),
      TextField(controller:search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search restaurants or cuisine',filled:true),onSubmitted:(_)=>loadRestaurants()),
      TextField(controller:pin,decoration:const InputDecoration(prefixIcon:Icon(Icons.location_on_outlined),hintText:'City or 6-digit PIN')),
      Align(alignment:Alignment.centerRight,child:TextButton(onPressed:loadRestaurants,child:const Text('Find food'))),
      const SizedBox(height:12),const Text('Restaurants near you',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
      if(loading)const Center(child:CircularProgressIndicator()),
      for(final r in restaurants) Card(color:const Color(0xFF222735),child:ListTile(leading:const CircleAvatar(child:Icon(Icons.restaurant)),title:Text(r['name']),subtitle:Text('${r['city']} · ${(r['cuisineTypes'] as List).join(' · ')}'),trailing:const Icon(Icons.chevron_right),onTap:()=>openMenu(r))),
      const SizedBox(height:18),Card(color:const Color(0xFF202020),child:ListTile(title:Text('Cart · ₹${(subtotal/100).toStringAsFixed(2)}'),subtitle:Text('${cart.length} item types · COD'),trailing:FilledButton(onPressed:cart.isEmpty?null:showCheckout,child:const Text('Checkout')))),
      if(token!=null)...[const SizedBox(height:16),const Text('Your orders',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),for(final o in orders)ListTile(title:Text('Order #${o['orderNumber']}'),subtitle:Text(o['status']),trailing:Text('₹${((o['totalPaise']??0)/100).toStringAsFixed(2)}'))]
    ]),
  );
}
