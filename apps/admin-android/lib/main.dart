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
import 'package:biteway_shared_services/shared_services.dart';
bool bitewayFirebaseReady = false;
String? bitewayFirebaseStartupError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Paint the first Flutter frame immediately; Firebase must never block app launch.
  runApp(const App());
  try {
    await Firebase.initializeApp();
    bitewayFirebaseReady = true;
  } catch (error) {
    bitewayFirebaseStartupError = error.toString();
  }
}
class App extends StatelessWidget{const App({super.key});@override Widget build(BuildContext c)=>MaterialApp(title:'Biteway Admin',theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF101426),useMaterial3:true,splashFactory:InkRipple.splashFactory,splashColor:Color(0xFF7185FF).withOpacity(.24),highlightColor:Color(0xFF7185FF).withOpacity(.10)).copyWith(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF7185FF),brightness:Brightness.dark)),home:const Home());}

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

class Home extends StatefulWidget{const Home({super.key});@override State<Home> createState()=>_HomeState();}
class _HomeState extends State<Home>{
 int selectedTab=0;
 static const base='https://admin.s-d.us.ci/api/v1/ops';
 static const store=FlutterSecureStorage();
 String? token;String message='';bool busy=false,showPassword=false;Map overview={},mapData={};List restaurants=[],partners=[],orders=[],offers=[];Timer? mapTimer;
 String offerDiscountType='percent';
 final offerCode=TextEditingController(),offerTitle=TextEditingController(),offerDescription=TextEditingController(),offerValue=TextEditingController(text:'10'),offerMinimum=TextEditingController(text:'0'),offerCap=TextEditingController(),offerMaxUses=TextEditingController();
 final email=TextEditingController(),password=TextEditingController(),partnerId=TextEditingController();
 Future<void> _syncAdminToken()async{
  final user=FirebaseAuth.instance.currentUser;
  if(user==null)return;
  if(!BitewayAdminAccess.isAuthorized(user))throw Exception('This account is not authorized to access the admin portal.');
  final fresh=await user.getIdToken();
  if(fresh!=null&&fresh!=token){token=fresh;await store.write(key:'bw_admin_token',value:token);}
 }
 Future<Map<String,dynamic>> api(String path,{String method='GET',Map<String,dynamic>? body})async{
  await _syncAdminToken();
  final h={'Content-Type':'application/json','Authorization':'Bearer $token'};final u=Uri.parse(base+path);
  final r=await(method=='GET'?http.get(u,headers:h):method=='PATCH'?http.patch(u,headers:h,body:jsonEncode(body??{})):http.post(u,headers:h,body:jsonEncode(body??{}))).timeout(const Duration(seconds:25));
  final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode<200||r.statusCode>=300)throw Exception(d['error']??'Request failed');return d;
 }
 Future<void> login()async{
  if (!bitewayFirebaseReady) throw Exception('Firebase is still starting. Please try again in a moment.');
  final credential=await FirebaseAuth.instance.signInWithEmailAndPassword(email:email.text.trim(),password:password.text);
  final user=credential.user;
  if(user==null)throw Exception('Sign-in failed. Please try again.');
  if(!BitewayAdminAccess.hasAllowedEmail(user)){await FirebaseAuth.instance.signOut();throw Exception('This account is not authorized to access the admin portal.');}
  if(!BitewayAdminAccess.isAuthorized(user)){await FirebaseAuth.instance.signOut();throw Exception('Please verify your email using the link sent to your inbox, then sign in again.');}
  token=await user.getIdToken();
  if(token==null)throw Exception('Could not create a secure session. Please try again.');
  await store.write(key:'bw_admin_token',value:token);
  try { await refresh(); } catch (_) { token=null; await store.delete(key:'bw_admin_token'); await FirebaseAuth.instance.signOut(); rethrow; }
 }
 Future<void> resetPassword()async{
  if (!bitewayFirebaseReady) throw Exception('Firebase is still starting. Please try again in a moment.');
  final address=email.text.trim();
  if(address.isEmpty)throw Exception('Enter your email address first.');
  await FirebaseAuth.instance.sendPasswordResetEmail(email:address);
  message='If the account is registered, a password reset link has been sent to its inbox.';
 }
 Future<void> loginWithGoogle() async {
  if (!bitewayFirebaseReady) throw Exception('Firebase is still starting. Please try again in a moment.');
  final account = await GoogleSignIn(serverClientId: '984887748005-d64mafh9lldem67sec8120660dj3el5u.apps.googleusercontent.com').signIn(); if (account == null) return;
  final googleAuth = await account.authentication;
  final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
  final result = await FirebaseAuth.instance.signInWithCredential(credential);
  if (!BitewayAdminAccess.hasAllowedEmail(result.user)) {
    await FirebaseAuth.instance.signOut();
    await GoogleSignIn().signOut();
    throw Exception('This account is not authorized to access the admin portal.');
  }
  if (!BitewayAdminAccess.isAuthorized(result.user)) {
    await FirebaseAuth.instance.signOut();
    await GoogleSignIn().signOut();
    throw Exception('Use a verified Google account to access the admin portal.');
  }
  token = await result.user?.getIdToken();
  if (token == null) throw Exception('Google sign-in did not return a Firebase ID token.');
  await store.write(key: 'bw_admin_token', value: token);
  try { await refresh(); } catch (_) { token=null; await store.delete(key:'bw_admin_token'); await FirebaseAuth.instance.signOut(); await GoogleSignIn().signOut(); rethrow; }
 }
 Future<void> refresh()async{final a=await api('/admin/overview'),b=await api('/admin/restaurants'),c=await api('/admin/delivery'),d=await api('/admin/orders'),m=await api('/admin/map'),o=await api('/admin/offers');overview=a;restaurants=b['items']??[];partners=c['items']??[];orders=d['items']??[];mapData=m;offers=o['items']??[];if(mounted)setState((){});}
 Future<void> createOffer()async{final rawValue=double.tryParse(offerValue.text.trim());final value=rawValue==null?null:(offerDiscountType=='fixed'?(rawValue*100).round():rawValue.round());final minimum=(double.tryParse(offerMinimum.text.trim())??0)*100;final cap=offerCap.text.trim().isEmpty?null:(double.tryParse(offerCap.text.trim())??-1)*100;final uses=offerMaxUses.text.trim().isEmpty?null:int.tryParse(offerMaxUses.text.trim());if(value==null||minimum<0||(cap!=null&&cap<100)||(uses!=null&&uses<1))throw Exception('Enter valid discount, minimum order and limits.');await api('/admin/offers',method:'POST',body:{'code':offerCode.text,'title':offerTitle.text,'description':offerDescription.text,'discountType':offerDiscountType,'discountValue':value,'minSubtotalPaise':minimum.round(),'maxDiscountPaise':cap?.round(),'maxUses':uses,'perUserLimit':1});offerCode.clear();offerTitle.clear();offerDescription.clear();offerCap.clear();offerMaxUses.clear();await refresh();}
 Future<void> toggleOffer(Map offer,bool active)async{await api('/admin/offers/${offer['id']}',method:'PATCH',body:{'isActive':active});await refresh();}
 Future<void> restore() async {
  try {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null && !BitewayAdminAccess.isAuthorized(currentUser)) {
      await FirebaseAuth.instance.signOut();
      await GoogleSignIn().signOut();
      token = null;
      await store.delete(key: 'bw_admin_token');
      message = 'This account is not authorized to access the admin portal.';
    } else if(currentUser!=null) {
      try {
        token=await currentUser.getIdToken(true);
        if(token==null)throw Exception('Could not restore the administrator session.');
        await store.write(key:'bw_admin_token',value:token);
        await refresh();
      } catch (_) {
        token=null;
        await store.delete(key:'bw_admin_token');
        await FirebaseAuth.instance.signOut();
        await GoogleSignIn().signOut();
      }
    } else {
      token=null;
      await store.delete(key:'bw_admin_token');
    }
  } catch (error) {
    if (mounted) setState(() => message = 'Startup recovery: $error');
  }
  if (mounted) setState(() {});
 }
 @override void initState(){super.initState();restore();mapTimer=Timer.periodic(const Duration(seconds:15),(_)=>refreshMap());}
 Future<void> refreshMap()async{if(token==null)return;try{final m=await api('/admin/map');if(mounted)setState(()=>mapData=m);}catch(_){}}
 bool partnerLocationFresh(Map p){
  final raw=p['locationUpdatedAt'];
  final stamp=raw==null?null:DateTime.tryParse('$raw');
  if(stamp==null)return false;
  final age=DateTime.now().toUtc().difference(stamp.toUtc());
  return age>=Duration.zero&&age<=const Duration(minutes:3);
 }
Widget _buildTabPage(int index) {
 switch(index) {
 case 1: return ListView(padding:const EdgeInsets.all(16),children:[
  const Text('Restaurant partners',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
  if(restaurants.where((x)=>x['status']=='pending').isEmpty) const Padding(padding:EdgeInsets.all(12),child:Text('No pending restaurant applications.')),
  for(final r in restaurants.where((x)=>x['status']=='pending')) Card(child:ListTile(title:Text(r['name']),subtitle:Text('${r['city']} · ${r['status']}'),trailing:Wrap(children:[IconButton(onPressed:()=>act(()=>decision('/admin/restaurants/${r['id']}/decision','approved')),icon:const Icon(Icons.check)),IconButton(onPressed:()=>act(()=>decision('/admin/restaurants/${r['id']}/decision','rejected')),icon:const Icon(Icons.close))]))),
  const Divider(height:28),
  const Text('Delivery partners',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
  if(partners.where((x)=>x['status']=='pending').isEmpty) const Padding(padding:EdgeInsets.all(12),child:Text('No pending delivery applications.')),
  for(final p in partners.where((x)=>x['status']=='pending')) Card(child:ListTile(title:Text(p['fullName']),subtitle:Text('${p['phone']} · ${p['userId']}'),trailing:Wrap(children:[IconButton(onPressed:()=>act(()=>decision('/admin/delivery/${p['userId']}/decision','approved')),icon:const Icon(Icons.check)),IconButton(onPressed:()=>act(()=>decision('/admin/delivery/${p['userId']}/decision','rejected')),icon:const Icon(Icons.close))]))),
 ]);
 case 2: return ListView(padding:const EdgeInsets.all(16),children:[
  const Text('All orders',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
  for(final o in orders) Card(child:ListTile(title:Text('#${o['orderNumber']} · ${o['restaurantName']}'),subtitle:Text('${o['status']} · ₹${((o['totalPaise']??0)/100).toStringAsFixed(2)}'))),
  field('Approved online partner user ID',partnerId),
  for(final o in orders.where((x)=>x['status']=='ready_for_pickup')) FilledButton(onPressed:busy?null:()=>act(()async{await api('/admin/orders/${o['id']}/assign',method:'POST',body:{'deliveryPartnerId':partnerId.text});await refresh();}),child:Text('Assign partner to #${o['orderNumber']}')),
 ]);
 case 3: return ListView(padding:const EdgeInsets.all(16),children:[
  const Text('Live operations map',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
  if((mapData['deliveryPartners']??[]).isEmpty&&(mapData['restaurants']??[]).isEmpty&&(mapData['activeOrders']??[]).isEmpty)
   const Padding(padding:EdgeInsets.all(18),child:Text('No live map locations available yet.')),
  if((mapData['deliveryPartners']??[]).isNotEmpty||(mapData['restaurants']??[]).isNotEmpty||(mapData['activeOrders']??[]).isNotEmpty)
   BitewayTrackingMap(height:440,points:[
    for(final p in (mapData['deliveryPartners']??[]))if(p['latitude']!=null&&p['longitude']!=null)BitewayMapPoint(latitude:double.parse('${p['latitude']}'),longitude:double.parse('${p['longitude']}'),color:'#7185FF',label:'Delivery partner'),
    for(final r in (mapData['restaurants']??[]))if(r['latitude']!=null&&r['longitude']!=null)BitewayMapPoint(latitude:double.parse('${r['latitude']}'),longitude:double.parse('${r['longitude']}'),color:'#11A6A0',label:'Restaurant'),
    for(final o in (mapData['activeOrders']??[]))if(o['dropLatitude']!=null&&o['dropLongitude']!=null)BitewayMapPoint(latitude:double.parse('${o['dropLatitude']}'),longitude:double.parse('${o['dropLongitude']}'),color:'#FFB52E',label:'Customer delivery'),
   ]),
 ]);

 default: return ListView(padding:const EdgeInsets.all(16),children:[
  const PremiumHero(accent:Color(0xFF7185FF),icon:Icons.local_offer_rounded,title:'Platform settings',subtitle:'Manage offers and platform controls.'),
  const Text('Create offer',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
  field('Coupon code (e.g. BITE10)',offerCode),field('Offer title',offerTitle),field('Short description',offerDescription),
  DropdownButtonFormField<String>(value:offerDiscountType,decoration:const InputDecoration(labelText:'Discount type'),items:const [DropdownMenuItem(value:'percent',child:Text('Percentage discount')),DropdownMenuItem(value:'fixed',child:Text('Fixed amount discount'))],onChanged:(v)=>setState(()=>offerDiscountType=v??'percent')),
  field(offerDiscountType=='percent'?'Discount percentage':'Discount amount in ₹',offerValue),field('Minimum order amount in ₹',offerMinimum),
  if(offerDiscountType=='percent')field('Maximum discount cap in ₹ (optional)',offerCap),field('Total uses limit (optional)',offerMaxUses),
  FilledButton.icon(onPressed:busy?null:()=>act(createOffer),icon:const Icon(Icons.add),label:const Text('Publish offer')),
  const Divider(height:30),const Text('Campaigns',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
  if(offers.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('No offers created yet.')),
  for(final o in offers)Card(child:SwitchListTile(value:o['isActive']==true,onChanged:busy?null:(v)=>act(()=>toggleOffer(o,v)),title:Text('${o['code']} · ${o['title']}'),subtitle:Text('${o['discountType']=='percent'?' ${o['discountValue']}% off':'₹${(o['discountValue']/100).toStringAsFixed(2)} off'} · used ${o['usedCount']} times · min ₹${(o['minSubtotalPaise']/100).toStringAsFixed(2)}'))),
 ]);
 }
}
 @override void dispose(){mapTimer?.cancel();super.dispose();}
 Future<void> act(Future<void> Function() fn)async{setState(() { busy=true; message=''; });try{await fn();if(message.isEmpty)message='Updated.';}catch(e){message=e.toString().replaceFirst('Exception: ','');}finally{if(mounted)setState(()=>busy=false);}}
 Future<void> decision(String path,String status)async{await api(path,method:'POST',body:{'status':status});await refresh();}
 Widget field(String label,TextEditingController c,{bool secret=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:7),child:TextField(controller:c,keyboardType:secret?TextInputType.text:TextInputType.emailAddress,autofillHints:secret?const [AutofillHints.password]:const [AutofillHints.username],obscureText:secret&&!showPassword,decoration:InputDecoration(labelText:label,prefixIcon:Icon(secret?Icons.lock_outline:Icons.admin_panel_settings_outlined),border:const OutlineInputBorder(),suffixIcon:secret?IconButton(onPressed:()=>setState(()=>showPassword=!showPassword),icon:Icon(showPassword?Icons.visibility_off:Icons.visibility)):null)));
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('BITEWAY ADMIN'),actions:[if(token!=null)IconButton(onPressed:busy?null:()=>act(refresh),icon:const Icon(Icons.refresh)),if(token!=null)IconButton(onPressed:()async{token=null;await store.delete(key:'bw_admin_token');await FirebaseAuth.instance.signOut();setState((){});},icon:const Icon(Icons.logout))]),body:IndexedStack(index:token!=null?selectedTab:0,children:[ListView(padding:const EdgeInsets.all(16),children:[const PremiumHero(accent:Color(0xFF7185FF),icon:Icons.space_dashboard_rounded,title:'Biteway command centre.',subtitle:'A clear view of every operation.'),const Text('Operations control centre',style:TextStyle(fontSize:26)),if(message.isNotEmpty)Text(message),
 if(token==null)...[Card(color:const Color(0xFF202941),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24)),child:Padding(padding:const EdgeInsets.all(22),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Icon(Icons.space_dashboard_rounded,size:68,color:Color(0xFF7185FF)),const SizedBox(height:14),const Text('Welcome back, Admin',textAlign:TextAlign.center,style:TextStyle(fontSize:25,fontWeight:FontWeight.bold)),const SizedBox(height:8),const Text('Sign in to manage Biteway operations.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white60)),const SizedBox(height:10),const Text('Restricted Access • Authorized personnel only',textAlign:TextAlign.center,style:TextStyle(color:Color(0xFFFFB52E),fontWeight:FontWeight.w700)),const SizedBox(height:18),field('Email address',email),field('Password',password,secret:true),Align(alignment:Alignment.centerRight,child:TextButton(onPressed:busy?null:()=>act(resetPassword),child:const Text('Forgot password?'))),FilledButton(onPressed:busy?null:()=>act(login),child:const Text('Sign in')),OutlinedButton.icon(onPressed:busy?null:()=>act(loginWithGoogle),icon:const Icon(Icons.g_mobiledata),label:const Text('Sign in with Google Workspace'))])))]
 else...[
 Wrap(children:overview.entries.map((e)=>Chip(label:Text('${e.key}: ${e.value}'))).toList()),
 const Text('Live map',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
 if((mapData['deliveryPartners']??[]).isEmpty&&(mapData['restaurants']??[]).isEmpty&&(mapData['activeOrders']??[]).isEmpty)const Text('No map coordinates available yet.'),
 if((mapData['deliveryPartners']??[]).isNotEmpty||(mapData['restaurants']??[]).isNotEmpty||(mapData['activeOrders']??[]).isNotEmpty)BitewayTrackingMap(height:300,points:[
  for(final p in (mapData['deliveryPartners']??[]))if(p['latitude']!=null&&p['longitude']!=null)BitewayMapPoint(latitude:double.parse('${p['latitude']}'),longitude:double.parse('${p['longitude']}'),color:'#7185FF',label:'Delivery partner'),
  for(final r in (mapData['restaurants']??[]))if(r['latitude']!=null&&r['longitude']!=null)BitewayMapPoint(latitude:double.parse('${r['latitude']}'),longitude:double.parse('${r['longitude']}'),color:'#11A6A0',label:'Restaurant'),
  for(final o in (mapData['activeOrders']??[]))if(o['dropLatitude']!=null&&o['dropLongitude']!=null)BitewayMapPoint(latitude:double.parse('${o['dropLatitude']}'),longitude:double.parse('${o['dropLongitude']}'),color:'#FFB52E',label:'Customer delivery'),
 ]),
 const Text('Restaurant approvals'),for(final r in restaurants.where((x)=>x['status']=='pending'))ListTile(title:Text(r['name']),subtitle:Text(r['city']),trailing:Wrap(children:[IconButton(onPressed:()=>act(()=>decision('/admin/restaurants/${r['id']}/decision','approved')),icon:const Icon(Icons.check)),IconButton(onPressed:()=>act(()=>decision('/admin/restaurants/${r['id']}/decision','rejected')),icon:const Icon(Icons.close))])),
 const Text('Delivery approvals'),for(final p in partners.where((x)=>x['status']=='pending'))ListTile(title:Text(p['fullName']),subtitle:Text('${p['phone']} · User ID: ${p['userId']}'),trailing:Wrap(children:[IconButton(onPressed:()=>act(()=>decision('/admin/delivery/${p['userId']}/decision','approved')),icon:const Icon(Icons.check)),IconButton(onPressed:()=>act(()=>decision('/admin/delivery/${p['userId']}/decision','rejected')),icon:const Icon(Icons.close))])),
 const Text('Approved online delivery partners'),for(final p in partners.where((x)=>x['status']=='approved'&&x['isOnline']==true&&partnerLocationFresh(x)))ListTile(title:Text(p['fullName']),subtitle:Text('User ID: ${p['userId']} · Online · GPS current'),trailing:TextButton(onPressed:()=>setState(()=>partnerId.text=p['userId']),child:const Text('Select'))),
 const Text('Orders'),field('Approved online partner user ID',partnerId),for(final o in orders)ListTile(title:Text('#${o['orderNumber']} · ${o['restaurantName']}'),subtitle:Text(o['status']),trailing:o['status']=='ready_for_pickup'?IconButton(onPressed:()=>act(()async{await api('/admin/orders/${o['id']}/assign',method:'POST',body:{'deliveryPartnerId':partnerId.text});await refresh();}),icon:const Icon(Icons.local_shipping)):null)
 ]]),_buildTabPage(1),_buildTabPage(2),_buildTabPage(3),_buildTabPage(4)]),
 bottomNavigationBar:(token != null)?BitewayBottomNavigation(selectedIndex:selectedTab,onDestinationSelected:(i)=>setState(()=>selectedTab=i),items:const [BitewayNavigationItem(icon:Icons.dashboard,label:'Dashboard'),BitewayNavigationItem(icon:Icons.people_alt,label:'Partners'),BitewayNavigationItem(icon:Icons.receipt_long,label:'Orders'),BitewayNavigationItem(icon:Icons.map,label:'Map'),BitewayNavigationItem(icon:Icons.settings,label:'Settings')]) : null);
}
