import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'location_picker.dart';
import 'package:biteway_shared_widgets/shared_widgets.dart';

bool bitewayFirebaseReady = false;
String? bitewayFirebaseStartupError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Paint the first Flutter frame immediately; Firebase must never block app launch.
  runApp(const BitewayApp());
  try {
    await Firebase.initializeApp();
    bitewayFirebaseReady = true;
  } catch (error) {
    bitewayFirebaseStartupError = error.toString();
  }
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
 int selectedTab=0;
  static const api = 'https://customer.s-d.us.ci/api/v1';
  static const firebaseKey = 'AIzaSyBX1koLbeFhVFzaQZNH4wKh56Pj1bDh9tg';
  static const storage = FlutterSecureStorage();
  String? token, email, selectedRestaurant, selectedAddressId, refreshToken;
  String signInProvider = 'password';
  String notice = '';
  bool loading = false, verified = false, guestMode = false, loginPasswordVisible = false;
  List restaurants = [], categories = [], orders = [], addresses = [], offers = [];
  final offerCode = TextEditingController();
  String offerMessage = '';
  int offerDiscountPaise = 0;
  final Map<String, Map<String, dynamic>> cart = {};
  final search = TextEditingController(), pin = TextEditingController(), loginEmail = TextEditingController(), loginPassword = TextEditingController();
  final recipient = TextEditingController(), phone = TextEditingController(), line = TextEditingController(), locality = TextEditingController(), city = TextEditingController(), state = TextEditingController(text: 'Andhra Pradesh');
  double? addressLatitude, addressLongitude;
  Timer? trackingTimer;

  Future<void> _saveCustomerSession(String? idToken,String? newRefreshToken) async {
    token=idToken;
    refreshToken=newRefreshToken??refreshToken;
    if(token!=null)await storage.write(key:'biteway_id_token',value:token!);
    if(refreshToken!=null)await storage.write(key:'biteway_refresh_token',value:refreshToken!);
  }
  Future<void> _refreshCustomerToken() async {
    if(refreshToken==null||refreshToken!.isEmpty)throw Exception('Please sign in again.');
    final response=await http.post(
      Uri.https('securetoken.googleapis.com','/v1/token',{'key':firebaseKey.trim()}),
      headers:{'Content-Type':'application/x-www-form-urlencoded'},
      body:Uri(queryParameters:{'grant_type':'refresh_token','refresh_token':refreshToken}).query,
    ).timeout(const Duration(seconds:25));
    final data=jsonDecode(response.body) as Map<String,dynamic>;
    if(response.statusCode!=200)throw Exception('Your saved login expired. Please sign in again.');
    await _saveCustomerSession(data['id_token']?.toString(),data['refresh_token']?.toString());
  }
  Future<Map<String,dynamic>> request(String path, {String method='GET', Map<String,dynamic>? body, bool auth=true}) async {
    final uri=Uri.parse('$api$path');
    Future<http.Response> send(){
      final headers=<String,String>{'Content-Type':'application/json'};
      if(auth&&token!=null)headers['Authorization']='Bearer $token';
      if(method=='GET')return http.get(uri,headers:headers);
      if(method=='DELETE')return http.delete(uri,headers:headers);
      return http.post(uri,headers:headers,body:jsonEncode(body??{}));
    }
    var response=await send().timeout(const Duration(seconds:25));
    if(auth&&response.statusCode==401&&refreshToken!=null){
      await _refreshCustomerToken();
      response=await send().timeout(const Duration(seconds:25));
    }
    final data=jsonDecode(response.body) as Map<String,dynamic>;
    if(response.statusCode<200||response.statusCode>=300)throw Exception(data['error']??'Request failed');
    return data;
  }

  @override
  void initState() { super.initState(); _restore(); loadOffers(); }
  Future<void> _restore() async {
    try {
      final saved = await storage.read(key:'biteway_id_token');
      refreshToken = await storage.read(key:'biteway_refresh_token');
      if (saved != null) {
        token=saved;
        if(refreshToken!=null)await _refreshCustomerToken();
        signInProvider = await storage.read(key:'biteway_sign_in_provider') ?? 'password';
        try {
          final account = await request('/auth/me');
          email = account['user']?['email']?.toString();
          verified=true;
          await loadAccount();
          await loadRestaurants();
        } catch (_) {
          token=null;
          verified=false;
          await storage.delete(key:'biteway_id_token');
          await storage.delete(key:'biteway_refresh_token');
        }
      }
    } catch (error) {
      if (mounted) notice = 'Startup recovery: $error';
    }
    if (mounted) setState(() {});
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
    email=emailValue; signInProvider='password';
    await _saveCustomerSession(d['idToken']?.toString(),d['refreshToken']?.toString());
    await storage.write(key:'biteway_sign_in_provider',value:signInProvider);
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
    if (!bitewayFirebaseReady) {
      throw Exception('Google sign-in is temporarily unavailable. Use email sign-in; startup details: ${bitewayFirebaseStartupError ?? "Firebase unavailable"}');
    }
    final account = await GoogleSignIn(serverClientId: '984887748005-d64mafh9lldem67sec8120660dj3el5u.apps.googleusercontent.com').signIn();
    if (account == null) return;
    final googleAuth = await account.authentication;
    final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
    final result = await FirebaseAuth.instance.signInWithCredential(credential);
    final googleToken = await result.user?.getIdToken();
    if (googleToken == null) throw Exception('Google sign-in did not return a Firebase ID token.');
    email = result.user?.email;
    signInProvider = 'google.com';
    await _saveCustomerSession(googleToken,result.user?.refreshToken);
    await storage.write(key: 'biteway_sign_in_provider', value: signInProvider);
    await request('/auth/firebase/session', method: 'POST', body: {'idToken': token});
    verified = true;
    await loadAccount();
    await loadRestaurants();
    if (mounted) setState(() {});
  }

  Future<void> _reauthenticateForAccountDeletion(String password) async {
    if (signInProvider == 'password') {
      if (password.isEmpty) throw Exception('Enter your current password to continue.');
      final response = await http.post(
        Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:signInWithPassword', {'key': firebaseKey.trim()}),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password, 'returnSecureToken': true}),
      ).timeout(const Duration(seconds: 25));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        throw Exception(data['error']?['message'] ?? 'Could not verify your password.');
      }
      if ((data['email'] ?? '').toString().toLowerCase() != (email ?? '').toLowerCase()) {
        throw Exception('The password belongs to a different account.');
      }
      await _saveCustomerSession(data['idToken']?.toString(),data['refreshToken']?.toString());
      if (token == null) throw Exception('Firebase did not return a fresh sign-in token.');
    } else {
      if (!bitewayFirebaseReady) throw Exception('Google sign-in is unavailable. Please try again.');
      final account = await GoogleSignIn(
        serverClientId: '984887748005-d64mafh9lldem67sec8120660dj3el5u.apps.googleusercontent.com',
      ).signIn();
      if (account == null) throw Exception('Google re-authentication was cancelled.');
      if (account.email.toLowerCase() != (email ?? '').toLowerCase()) {
        await GoogleSignIn().signOut();
        throw Exception('Please re-authenticate with the same Google account used for Biteway.');
      }
      final googleAuth = await account.authentication;
      final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
      final result = await FirebaseAuth.instance.signInWithCredential(credential);
      if (result.user?.email?.toLowerCase() != (email ?? '').toLowerCase()) {
        throw Exception('Please re-authenticate with the same Google account used for Biteway.');
      }
      final freshToken=await result.user?.getIdToken(true);
      if(freshToken==null)throw Exception('Google sign-in did not return a fresh Firebase token.');
      await _saveCustomerSession(freshToken,result.user?.refreshToken);
    }
    await storage.write(key: 'biteway_id_token', value: token);
  }

  Future<void> showDeleteAccount() async {
    if (token == null || !verified) return;
    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Biteway account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('This permanently deletes your sign-in account and removes your saved addresses and profile details. Completed order records are anonymized and retained for operational and legal records.'),
            const SizedBox(height: 12),
            if (signInProvider == 'password')
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current password', border: OutlineInputBorder()),
              )
            else
              const Text('You will be asked to sign in again with the same Google account.'),
            const SizedBox(height: 8),
            const Text('You cannot undo this action.', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Keep account')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continue to delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      passwordController.dispose();
      return;
    }
    if (mounted) setState(() { loading = true; notice = 'Verifying your sign-in…'; });
    try {
      await _reauthenticateForAccountDeletion(passwordController.text);
      await request('/account', method: 'DELETE');
      trackingTimer?.cancel();
      try { await FirebaseAuth.instance.signOut(); } catch (_) {}
      try { await GoogleSignIn().signOut(); } catch (_) {}
      await storage.delete(key: 'biteway_id_token');
      await storage.delete(key: 'biteway_refresh_token');
      await storage.delete(key: 'biteway_sign_in_provider');
      token = null;
      email = null;
      verified = false;
      guestMode = false;
      signInProvider = 'password';
      addresses = [];
      orders = [];
      cart.clear();
      selectedAddressId = null;
      selectedRestaurant = null;
      selectedTab = 0;
      if (mounted) setState(() => notice = 'Your Biteway account has been deleted.');
    } catch (error) {
      if (mounted) setState(() => notice = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      passwordController.dispose();
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> loadAccount() async {
    final a=await request('/addresses'),o=await request('/orders');
    addresses=a['items']??[];orders=o['items']??[];if(addresses.isNotEmpty&&(selectedAddressId==null||!addresses.any((x)=>x['id']==selectedAddressId)))selectedAddressId=(addresses.firstWhere((x)=>x['isDefault']==true,orElse:()=>addresses.first))['id'];
    trackingTimer?.cancel();trackingTimer=Timer.periodic(const Duration(seconds:20),(_)async{if(token==null)return;try{final latest=await request('/orders');if(mounted)setState(()=>orders=latest['items']??[]);}catch(_){}});
    if(addresses.isEmpty && verified){Future.delayed(const Duration(milliseconds:900),(){if(mounted && verified && addresses.isEmpty)showAddressSetup();});}
  }
  Future<void> openMenu(Map restaurant) async {
    try {
      final restaurantId = restaurant['id'];
      if (cart.isNotEmpty && selectedRestaurant != null && selectedRestaurant != restaurantId) {
        final replaceCart = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Start a new restaurant cart?'),
            content: const Text('Your cart contains items from another restaurant. Clear it before adding items from this restaurant?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep current cart')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear cart')),
            ],
          ),
        );
        if (replaceCart != true) return;
        cart.clear();
      }
      final r=await http.get(Uri.parse('$api/restaurants/${restaurant['id']}/menu'),headers:{'Authorization':'Bearer $token'});final d=jsonDecode(r.body);if(r.statusCode!=200)throw Exception(d['error']??'Menu unavailable');
      setState(()=>selectedRestaurant=restaurantId);
      if(!mounted)return;
      showModalBottomSheet(context:context,isScrollControlled:true,backgroundColor:const Color(0xFF191919),builder:(ctx)=>SafeArea(child:DraggableScrollableSheet(expand:false,initialChildSize:.85,builder:(ctx,scroll)=>ListView(controller:scroll,padding:const EdgeInsets.all(20),children:[
        Text(restaurant['name'],style:const TextStyle(fontSize:25,fontWeight:FontWeight.bold)),const SizedBox(height:12),
        for(final cat in (d['categories'] as List)) ...[
          Text(cat['name'],style:const TextStyle(color:BitewayApp.orange,fontSize:19,fontWeight:FontWeight.bold)),
          for(final item in (cat['items'] as List)) ListTile(title:Text(item['name']),subtitle:Text('₹${(item['pricePaise']/100).toStringAsFixed(2)}'),trailing:IconButton(icon:const Icon(Icons.add_circle,color:BitewayApp.orange),onPressed:(){setState((){final id=item['id'];cart[id]={'item':item,'quantity':(cart[id]?['quantity']??0)+1};});}))
        ]
      ]))));
    }catch(e){setState(()=>notice=e.toString());}
  }
  int get subtotal => cart.values.fold(0,(s,x)=>s+(x['item']['pricePaise'] as int)*(x['quantity'] as int));
  Future<void> saveAddress() async {
    final d=await request('/addresses',method:'POST',body:{'recipientName':recipient.text,'phone':phone.text,'addressLine':line.text,'locality':locality.text,'city':city.text,'state':state.text,'postalCode':pin.text,'latitude':addressLatitude,'longitude':addressLongitude,'label':'Home','isDefault':true});
    addresses=[d,...addresses];selectedAddressId=d['id'];setState(()=>notice='Delivery address saved and selected for checkout.');
  }
  Future<void> showAddressSetup() async {
    final location=await BitewayLocationPicker.show(context);
    if(location==null || !mounted)return;
    line.text=location.addressLine;locality.text=location.locality;city.text=location.city;state.text=location.state;pin.text=location.postalCode;
    addressLatitude=location.latitude;addressLongitude=location.longitude;
    await showDialog(context:context,builder:(ctx)=>AlertDialog(title:const Text('Complete delivery address'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      Text('Map pin confirmed: ${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}'),
      TextField(controller:recipient,decoration:const InputDecoration(labelText:'Recipient name')),
      TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Phone number')),
      TextField(controller:line,decoration:const InputDecoration(labelText:'House / street / building')),
      TextField(controller:locality,decoration:const InputDecoration(labelText:'Area / landmark')),
      TextField(controller:city,decoration:const InputDecoration(labelText:'City')),
      TextField(controller:state,decoration:const InputDecoration(labelText:'State')),
      TextField(controller:pin,keyboardType:TextInputType.number,maxLength:6,decoration:const InputDecoration(labelText:'6-digit PIN code',counterText:'')),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()async{try{await saveAddress();if(ctx.mounted)Navigator.pop(ctx);}catch(e){if(mounted)setState(()=>notice=e.toString());}},child:const Text('Save address'))]));
  }
  Future<void> loadOffers() async {
    try { final r=await http.get(Uri.parse('$api/offers'),headers:{'Authorization':'Bearer $token'}); if(r.statusCode==200){final d=jsonDecode(r.body);if(mounted)setState(()=>offers=d['items']??[]);} } catch (_) {}
  }
  Future<void> applyOffer() async {
    if(mounted)setState((){offerDiscountPaise=0;offerMessage='Checking coupon…';});
    if(token==null)throw Exception('Sign in to apply a coupon.');
    if(selectedRestaurant==null||cart.isEmpty)throw Exception('Add items from a restaurant first.');
    final d=await request('/offers/validate',method:'POST',body:{'code':offerCode.text.trim(),'restaurantId':selectedRestaurant,'items':cart.entries.map((e)=>{'menuItemId':e.key,'quantity':e.value['quantity']}).toList()});
    if(mounted)setState((){offerDiscountPaise=d['discountPaise']??0;offerMessage='${d['title']} applied · save ₹${(offerDiscountPaise/100).toStringAsFixed(2)}';});
  }
  Future<void> placeOrder() async {
    if(token==null)throw Exception('Sign in before placing an order.');
    if(addresses.isEmpty)throw Exception('Add a delivery address first.');
    if(selectedRestaurant==null)throw Exception('Choose items from one restaurant.');
    final d=await request('/orders',method:'POST',body:{'addressId':selectedAddressId??addresses.first['id'],'paymentMethod':'cash_on_delivery','offerCode':offerDiscountPaise>0?offerCode.text.trim():null,'items':cart.entries.map((e)=>{'menuItemId':e.key,'quantity':e.value['quantity']}).toList()});
    cart.clear();offerCode.clear();offerDiscountPaise=0;offerMessage='';orders=[d['order'],...orders];setState(()=>notice='Order #${d['order']['orderNumber']} placed successfully.');
  }
  Future<void> cancelOrder(String id) async {
    await request('/orders/$id/cancel',method:'POST');
    final latest=await request('/orders');
    if(mounted)setState(() { orders=latest['items']??[]; notice='Order cancelled successfully.'; });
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
      const Divider(),const Text('Have a coupon?',style:TextStyle(fontWeight:FontWeight.bold)),
      Row(children:[Expanded(child:TextField(controller:offerCode,textCapitalization:TextCapitalization.characters,onChanged:(_){if(offerDiscountPaise!=0||offerMessage.isNotEmpty)setState((){offerDiscountPaise=0;offerMessage='';});},decoration:const InputDecoration(hintText:'Enter offer code',border:OutlineInputBorder()))),const SizedBox(width:8),OutlinedButton(onPressed:loading?null:()async{try{await applyOffer();if(ctx.mounted)(ctx as Element).markNeedsBuild();}catch(e){setState(()=>offerMessage=e.toString().replaceFirst('Exception: ',''));}},child:const Text('Apply'))]),
      if(offerMessage.isNotEmpty)Padding(padding:const EdgeInsets.only(top:6),child:Text(offerMessage,style:TextStyle(color:offerDiscountPaise>0?Colors.green:Colors.redAccent))),
      if(offerDiscountPaise>0)Text('Discount: −₹${(offerDiscountPaise/100).toStringAsFixed(2)}'),
      const Divider(),const Text('Delivery address',style:TextStyle(fontWeight:FontWeight.bold)),
      if(addresses.isEmpty)...[
        const Text('Detect your current location and confirm the pin on the map.'),
        FilledButton.icon(onPressed:showAddressSetup,icon:const Icon(Icons.my_location),label:const Text('Choose delivery location')),
      ]else DropdownButtonFormField<String>(value:selectedAddressId,decoration:const InputDecoration(labelText:'Choose delivery address',border:OutlineInputBorder()),items:[for(final a in addresses)DropdownMenuItem<String>(value:a['id'],child:Text('${a['label']} · ${a['addressLine']}, ${a['city']}',maxLines:2,overflow:TextOverflow.ellipsis))],onChanged:(value)=>setState(()=>selectedAddressId=value)),
      const SizedBox(height:12),const Text('Payment: Cash on delivery'),
      FilledButton(onPressed:()async{try{await placeOrder();if(ctx.mounted)Navigator.pop(ctx);}catch(e){setState(()=>notice=e.toString());}},child:const Text('Place order')),
    ]))));
  }
Widget _buildTabPage(int index) {
 switch(index) {
 case 1: return ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Find your next favourite',style:TextStyle(fontSize:25,fontWeight:FontWeight.bold,color:Color(0xFF171923))),
  TextField(controller:search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search restaurants or cuisine',filled:true),onSubmitted:(_)=>loadRestaurants()),
  TextField(controller:pin,decoration:const InputDecoration(prefixIcon:Icon(Icons.location_on_outlined),hintText:'City or 6-digit PIN')),
  Align(alignment:Alignment.centerRight,child:TextButton(onPressed:loadRestaurants,child:const Text('Search'))),
  for(final r in restaurants) Card(color:Colors.white,child:ListTile(leading:const CircleAvatar(child:Icon(Icons.restaurant)),title:Text(r['name'],style:const TextStyle(color:Color(0xFF171923))),subtitle:Text(r['city']),trailing:const Icon(Icons.chevron_right),onTap:()=>openMenu(r))),
 ]);
 case 2: return ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Your orders',style:TextStyle(fontSize:25,fontWeight:FontWeight.bold)),
  if(token==null) const Card(child:ListTile(leading:Icon(Icons.lock_outline),title:Text('Sign in to view your orders'),subtitle:Text('Your order history and live tracking appear here.'))),
  if(token!=null&&orders.isEmpty) const Padding(padding:EdgeInsets.all(20),child:Text('No orders yet. Your orders will appear here.')),
  for(final o in orders) Card(child:Column(children:[
   ListTile(title:Text('Order #${o['orderNumber']}'),subtitle:Text('${o['status']} · ₹${((o['totalPaise']??0)/100).toStringAsFixed(2)}')),
   if(o['status']=='placed') Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:loading?null:()async{setState(()=>loading=true);try{await cancelOrder(o['id']);}catch(e){if(mounted)setState(()=>notice=e.toString());}finally{if(mounted)setState(()=>loading=false);}},icon:const Icon(Icons.cancel_outlined),label:const Text('Cancel order'))),
   if(o['deliveryLatitude']!=null&&o['deliveryLongitude']!=null) Padding(padding:const EdgeInsets.all(10),child:BitewayTrackingMap(height:190,points:[BitewayMapPoint(latitude:double.parse('${o['deliveryLatitude']}'),longitude:double.parse('${o['deliveryLongitude']}'),color:'#FF5B45',label:'Delivery partner'),if(o['restaurantLatitude']!=null&&o['restaurantLongitude']!=null)BitewayMapPoint(latitude:double.parse('${o['restaurantLatitude']}'),longitude:double.parse('${o['restaurantLongitude']}'),color:'#11A6A0',label:'Restaurant'),if(o['customerLatitude']!=null&&o['customerLongitude']!=null)BitewayMapPoint(latitude:double.parse('${o['customerLatitude']}'),longitude:double.parse('${o['customerLongitude']}'),color:'#FFB52E',label:'Your address')])),
  ])),
 ]);
 case 3: return ListView(padding:const EdgeInsets.all(18),children:[
  const PremiumHero(accent:BitewayApp.orange,icon:Icons.local_offer_rounded,title:'Biteway Offers',subtitle:'Verified deals and coupon codes.'),
  if(offers.isEmpty)const Card(color:Colors.white,child:Padding(padding:EdgeInsets.all(22),child:Column(children:[Icon(Icons.sell_outlined,size:46,color:BitewayApp.orange),SizedBox(height:10),Text('No active offers right now',style:TextStyle(color:Color(0xFF171923),fontSize:18,fontWeight:FontWeight.bold)),SizedBox(height:6),Text('Check again soon for new Biteway deals.',textAlign:TextAlign.center,style:TextStyle(color:Color(0xFF777B84)))]))),
  for(final o in offers)Card(color:Colors.white,child:ListTile(leading:const CircleAvatar(backgroundColor:Color(0xFFFFE8E3),child:Icon(Icons.local_offer,color:BitewayApp.orange)),title:Text(o['title'],style:const TextStyle(color:Color(0xFF171923),fontWeight:FontWeight.bold)),subtitle:Text('${o['description']??''} · Code: ${o['code']}\nMinimum order ₹${(o['minSubtotalPaise']/100).toStringAsFixed(2)}',style:const TextStyle(color:Color(0xFF777B84))),trailing:IconButton(icon:const Icon(Icons.copy,color:BitewayApp.orange),onPressed:(){offerCode.text=o['code'];setState(()=>notice='Coupon ${o['code']} copied into checkout code field.');}))),
 ]);
 default: return ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Your profile',style:TextStyle(fontSize:25,fontWeight:FontWeight.bold,color:Color(0xFF171923))),
  Card(color:Colors.white,child:ListTile(leading:const CircleAvatar(child:Icon(Icons.person)),title:Text(email??'Guest account',style:const TextStyle(color:Color(0xFF171923))),subtitle:Text(verified?'Biteway customer':'Browse mode'))),
  const SizedBox(height:12),const Text('Saved delivery addresses',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:Color(0xFF171923))),
  if(addresses.isEmpty) const Text('No saved addresses yet.'),
  for(final a in addresses) Card(color:Colors.white,child:ListTile(leading:const Icon(Icons.location_on,color:BitewayApp.orange),title:Text(a['label']??'Address',style:const TextStyle(color:Color(0xFF171923))),subtitle:Text('${a['addressLine']}, ${a['city']} · ${a['postalCode']}',style:const TextStyle(color:Color(0xFF777B84))),trailing:a['isDefault']==true?const Icon(Icons.check_circle,color:BitewayApp.orange):null)),
  if(token!=null) FilledButton.icon(onPressed:showAddressSetup,icon:const Icon(Icons.add_location_alt),label:const Text('Add / change address')),
  if(token!=null) const SizedBox(height:20),
  if(token!=null) OutlinedButton.icon(
    onPressed: loading ? null : showDeleteAccount,
    icon: const Icon(Icons.delete_forever_outlined, color: Colors.redAccent),
    label: const Text('Delete my account', style: TextStyle(color: Colors.redAccent)),
    style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.redAccent)),
  ),
  if(token==null) FilledButton(onPressed:showAuth,child:const Text('Sign in')),
 ]);
 }
}
  @override
  void dispose(){trackingTimer?.cancel();search.dispose();pin.dispose();loginEmail.dispose();loginPassword.dispose();recipient.dispose();phone.dispose();line.dispose();locality.dispose();city.dispose();state.dispose();offerCode.dispose();super.dispose();}
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor:const Color(0xFFF7F7F5),
    appBar:AppBar(backgroundColor:const Color(0xFFF7F7F5),foregroundColor:const Color(0xFF171923),elevation:0,title:const Text('♡  BITEWAY',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:.4)),actions:[
      if(token!=null)IconButton(onPressed:()async{trackingTimer?.cancel();trackingTimer=null;token=null;verified=false;guestMode=false;email=null;await storage.delete(key:'biteway_id_token');await storage.delete(key:'biteway_refresh_token');await storage.delete(key:'biteway_sign_in_provider');setState((){});},icon:const Icon(Icons.logout)),
      if(guestMode&&!verified)TextButton(onPressed:showAuth,child:const Text('Sign in'))
    ]),
    body:IndexedStack(index:(verified || guestMode)?selectedTab:0,children:[!verified&&!guestMode
      ?SafeArea(child:LayoutBuilder(builder:(context,box)=>SingleChildScrollView(child:Column(children:[
        SizedBox(height:box.maxHeight*.40,child:Stack(fit:StackFit.expand,children:[
          Image.network('https://images.unsplash.com/photo-1565557623262-b51c2513a641?w=1200&auto=format&fit=crop',fit:BoxFit.cover,
            errorBuilder:(c,e,s)=>Container(color:const Color(0xFF4A3025),child:const Icon(Icons.restaurant,size:90,color:Colors.white))),
          Container(decoration:const BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0x99000000),Colors.transparent,Color(0x33000000)]))),
          const Positioned(left:24,top:22,child:Text('♡  BITEWAY',style:TextStyle(color:Colors.white,fontSize:24,fontWeight:FontWeight.w900)))
        ])),
        Transform.translate(offset:const Offset(0,-28),child:Container(width:double.infinity,constraints:const BoxConstraints(maxWidth:520),padding:const EdgeInsets.fromLTRB(26,30,26,28),
          decoration:const BoxDecoration(color:Colors.white,borderRadius:BorderRadius.vertical(top:Radius.circular(34))),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            const Text('Order your favorite food',textAlign:TextAlign.center,style:TextStyle(color:Color(0xFF171923),fontSize:25,fontWeight:FontWeight.w800)),
            const SizedBox(height:7),const Text('Get fresh, hot meals delivered in minutes',textAlign:TextAlign.center,style:TextStyle(color:Color(0xFF777B84),fontSize:15)),
            const SizedBox(height:24),
            if(notice.isNotEmpty)Padding(padding:const EdgeInsets.only(bottom:12),child:Text(notice,textAlign:TextAlign.center,style:const TextStyle(color:BitewayApp.orange))),
            OutlinedButton.icon(style:OutlinedButton.styleFrom(foregroundColor:const Color(0xFF202431),minimumSize:const Size.fromHeight(54),side:const BorderSide(color:Color(0xFFD8DADF)),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),
              onPressed:loading?null:()async{try{await signInWithGoogle();}catch(e){if(mounted)setState(()=>notice=e.toString());}},
              icon:const Icon(Icons.g_mobiledata,size:30,color:Color(0xFF4285F4)),label:const Text('Continue with Google',style:TextStyle(fontWeight:FontWeight.w700,fontSize:16))),
            const SizedBox(height:18),const Row(children:[Expanded(child:Divider(color:Color(0xFFE0E1E4))),Padding(padding:EdgeInsets.symmetric(horizontal:12),child:Text('or sign in with email',style:TextStyle(color:Color(0xFF858993)))),Expanded(child:Divider(color:Color(0xFFE0E1E4)))]),
            const SizedBox(height:16),
            TextField(controller:loginEmail,keyboardType:TextInputType.emailAddress,autofillHints:const [AutofillHints.email],decoration:InputDecoration(hintText:'Email address',prefixIcon:const Icon(Icons.mail_outline),filled:true,fillColor:Colors.white,border:OutlineInputBorder(borderRadius:BorderRadius.circular(13),borderSide:const BorderSide(color:Color(0xFFD8DADF))),enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(13),borderSide:const BorderSide(color:Color(0xFFD8DADF))))),
            const SizedBox(height:12),
            TextField(controller:loginPassword,obscureText:!loginPasswordVisible,autofillHints:const [AutofillHints.password],decoration:InputDecoration(hintText:'Password',prefixIcon:const Icon(Icons.lock_outline),suffixIcon:TextButton(onPressed:()=>setState(()=>loginPasswordVisible=!loginPasswordVisible),child:Text(loginPasswordVisible?'Hide':'Show')),filled:true,fillColor:Colors.white,border:OutlineInputBorder(borderRadius:BorderRadius.circular(13),borderSide:const BorderSide(color:Color(0xFFD8DADF))),enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(13),borderSide:const BorderSide(color:Color(0xFFD8DADF))))),
            const SizedBox(height:4),Align(alignment:Alignment.centerRight,child:TextButton(onPressed:()async{try{await sendPasswordReset(loginEmail.text);}catch(e){if(mounted)setState(()=>notice=e.toString());}},child:const Text('Forgot password?',style:TextStyle(color:Color(0xFF5D626E))))),
            SizedBox(height:54,child:FilledButton(style:FilledButton.styleFrom(backgroundColor:BitewayApp.orange,foregroundColor:Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13))),onPressed:loading?null:()async{try{await authenticate(register:false,emailValue:loginEmail.text.trim(),password:loginPassword.text);}catch(e){if(mounted)setState(()=>notice=e.toString());}},child:const Text('Sign In  →',style:TextStyle(fontSize:17,fontWeight:FontWeight.bold)))),
            const SizedBox(height:16),Center(child:Wrap(alignment:WrapAlignment.center,children:[const Text("Don't have an account? ",style:TextStyle(color:Color(0xFF666B75))),TextButton(onPressed:loading?null:()async{try{await authenticate(register:true,emailValue:loginEmail.text.trim(),password:loginPassword.text);}catch(e){if(mounted)setState(()=>notice=e.toString());}},style:TextButton.styleFrom(padding:EdgeInsets.zero),child:const Text('Sign up',style:TextStyle(color:BitewayApp.orange,fontWeight:FontWeight.bold)))])),
            Center(child:TextButton(onPressed:()async{setState(()=>guestMode=true);await loadRestaurants();},child:const Text('Browse as Guest',style:TextStyle(color:Color(0xFF242936),fontWeight:FontWeight.w700)))),
            const SizedBox(height:10),const Text('By continuing, you agree to our Terms of Service & Privacy Policy',textAlign:TextAlign.center,style:TextStyle(color:Color(0xFF92959C),fontSize:11))
          ])
        ))
      ]))))
      :ListView(padding:const EdgeInsets.all(18),children:[
        if(guestMode&&!verified)Align(alignment:Alignment.centerRight,child:TextButton(onPressed:showAuth,child:const Text('Sign in'))),
        const Text('Good food. Good mood.',style:TextStyle(color:Color(0xFF171923),fontSize:28,fontWeight:FontWeight.bold)),
        Text(email??'Discover meals around your delivery location.',style:const TextStyle(color:Color(0xFF777B84))),
        if(token!=null)Card(color:Colors.white,child:ListTile(leading:const Icon(Icons.location_on,color:BitewayApp.orange),title:Text(addresses.isEmpty?'Add delivery address':'Deliver to ${addresses.first['city']}',style:const TextStyle(color:Color(0xFF171923),fontWeight:FontWeight.bold)),subtitle:Text(addresses.isEmpty?'Detect your GPS location and confirm the map pin':'${addresses.first['addressLine']}, ${addresses.first['postalCode']}',style:const TextStyle(color:Color(0xFF777B84))),trailing:TextButton(onPressed:showAddressSetup,child:Text(addresses.isEmpty?'ADD':'CHANGE')))),
        if(notice.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(notice,style:const TextStyle(color:BitewayApp.orange))),
        TextField(controller:search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search restaurants or cuisine',filled:true),onSubmitted:(_)=>loadRestaurants()),
        TextField(controller:pin,decoration:const InputDecoration(prefixIcon:Icon(Icons.location_on_outlined),hintText:'City or 6-digit PIN')),
        Align(alignment:Alignment.centerRight,child:TextButton(onPressed:loadRestaurants,child:const Text('Find food'))),
        const SizedBox(height:12),const Text('Restaurants near you',style:TextStyle(color:Color(0xFF171923),fontSize:21,fontWeight:FontWeight.bold)),
        if(loading)const Center(child:CircularProgressIndicator()),
        for(final r in restaurants)Card(color:Colors.white,child:ListTile(leading:const CircleAvatar(child:Icon(Icons.restaurant)),title:Text(r['name'],style:const TextStyle(color:Color(0xFF171923))),subtitle:Text('${r['city']} · ${(r['cuisineTypes'] as List).join(' · ')}'),trailing:const Icon(Icons.chevron_right),onTap:()=>openMenu(r))),
        const SizedBox(height:18),Card(color:Colors.white,child:ListTile(title:Text('Cart · ₹${(subtotal/100).toStringAsFixed(2)}',style:const TextStyle(color:Color(0xFF171923))),subtitle:Text('${cart.length} item types · COD'),trailing:FilledButton(onPressed:cart.isEmpty?null:showCheckout,child:const Text('Checkout')))),
        if(token!=null)...[const SizedBox(height:16),const Text('Your orders',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),for(final o in orders)...[ListTile(title:Text('Order #${o['orderNumber']}'),subtitle:Text(o['status']),trailing:Text('₹${((o['totalPaise']??0)/100).toStringAsFixed(2)}')),if(o['status']=='placed')Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:loading?null:()async{setState(()=>loading=true);try{await cancelOrder(o['id']);}catch(e){if(mounted)setState(()=>notice=e.toString());}finally{if(mounted)setState(()=>loading=false);}},icon:const Icon(Icons.cancel_outlined),label:const Text('Cancel order'))),if(o['deliveryLatitude']!=null&&o['deliveryLongitude']!=null)Padding(padding:const EdgeInsets.only(bottom:12),child:BitewayTrackingMap(height:190,points:[BitewayMapPoint(latitude:double.parse('${o['deliveryLatitude']}'),longitude:double.parse('${o['deliveryLongitude']}'),color:'#FF5B45',label:'Delivery partner'),if(o['restaurantLatitude']!=null&&o['restaurantLongitude']!=null)BitewayMapPoint(latitude:double.parse('${o['restaurantLatitude']}'),longitude:double.parse('${o['restaurantLongitude']}'),color:'#11A6A0',label:'Restaurant'),if(o['customerLatitude']!=null&&o['customerLongitude']!=null)BitewayMapPoint(latitude:double.parse('${o['customerLatitude']}'),longitude:double.parse('${o['customerLongitude']}'),color:'#FFB52E',label:'Delivery address')]))]]
      ])
  ,_buildTabPage(1),_buildTabPage(2),_buildTabPage(3),_buildTabPage(4)]),
 bottomNavigationBar:(verified || guestMode)?BitewayBottomNavigation(selectedIndex:selectedTab,onDestinationSelected:(i)=>setState(()=>selectedTab=i),items:const [BitewayNavigationItem(icon:Icons.home,label:'Home'),BitewayNavigationItem(icon:Icons.search,label:'Search'),BitewayNavigationItem(icon:Icons.receipt_long,label:'Orders'),BitewayNavigationItem(icon:Icons.local_offer,label:'Offers'),BitewayNavigationItem(icon:Icons.person,label:'Profile')]) : null);
}
