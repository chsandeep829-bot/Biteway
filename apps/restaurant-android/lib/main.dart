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
  runApp(const PartnerApp());
  try {
    await Firebase.initializeApp();
    bitewayFirebaseReady = true;
  } catch (error) {
    bitewayFirebaseStartupError = error.toString();
  }
}
class PartnerApp extends StatelessWidget{const PartnerApp({super.key});@override Widget build(BuildContext c)=>MaterialApp(title:'Biteway Partner',debugShowCheckedModeBanner:false,theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF101C21),useMaterial3:true,splashFactory:InkRipple.splashFactory,splashColor:Color(0xFF11A6A0).withOpacity(.24),highlightColor:Color(0xFF11A6A0).withOpacity(.10)).copyWith(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF11A6A0),brightness:Brightness.dark)),home:const PartnerHome());}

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

class PartnerHome extends StatefulWidget{const PartnerHome({super.key});@override State<PartnerHome> createState()=>_PartnerHomeState();}
class _PartnerHomeState extends State<PartnerHome>{
 int selectedTab=0;
 static const base='https://restaurant.s-d.us.ci/api/v1',key='AIzaSyBX1koLbeFhVFzaQZNH4wKh56Pj1bDh9tg',store=FlutterSecureStorage();
 String? token,restaurantId,refreshToken;bool verified=false;String message='';bool busy=false,showPassword=false;List restaurants=[],orders=[],menuItems=[];
 double? restaurantLatitude,restaurantLongitude;bool _locationPromptShown=false;Timer? ordersTimer;
 TextEditingController locality=TextEditingController();
 final email=TextEditingController(),password=TextEditingController(),name=TextEditingController(),phone=TextEditingController(),address=TextEditingController(),city=TextEditingController(),pin=TextEditingController(),fssai=TextEditingController(),category=TextEditingController(),item=TextEditingController(),price=TextEditingController(),categoryId=TextEditingController();
 Future<void> _savePartnerSession(String? idToken,String? newRefreshToken)async{
  token=idToken;refreshToken=newRefreshToken??refreshToken;
  if(token!=null)await store.write(key:'bw_partner_token',value:token!);
  if(refreshToken!=null)await store.write(key:'bw_partner_refresh_token',value:refreshToken!);
 }
 Future<void> _refreshPartnerToken()async{
  if(refreshToken==null||refreshToken!.isEmpty)throw Exception('Please sign in again.');
  final r=await http.post(Uri.https('securetoken.googleapis.com','/v1/token',{'key':key.trim()}),headers:{'Content-Type':'application/x-www-form-urlencoded'},body:Uri(queryParameters:{'grant_type':'refresh_token','refresh_token':refreshToken}).query).timeout(const Duration(seconds:25));
  final d=jsonDecode(r.body) as Map<String,dynamic>;
  if(r.statusCode!=200)throw Exception('Your saved login expired. Please sign in again.');
  await _savePartnerSession(d['id_token']?.toString(),d['refresh_token']?.toString());
 }
 Future<Map<String,dynamic>> request(String path,{String method='GET',Map<String,dynamic>? body,bool ops=true})async{
  final uri=Uri.parse(base+(ops?'/ops':'')+path);
  Future<http.Response> send(){final headers={'Content-Type':'application/json','Authorization':'Bearer $token'};if(method=='GET')return http.get(uri,headers:headers);if(method=='PATCH')return http.patch(uri,headers:headers,body:jsonEncode(body??{}));return http.post(uri,headers:headers,body:jsonEncode(body??{}));}
  var r=await send().timeout(const Duration(seconds:25));
  if(r.statusCode==401&&refreshToken!=null){await _refreshPartnerToken();r=await send().timeout(const Duration(seconds:25));}
  final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode<200||r.statusCode>=300)throw Exception(d['error']??'Request failed');return d;
 }
 Future<void> login(bool create)async{final ep=create?'accounts:signUp':'accounts:signInWithPassword';final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/$ep',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'email':email.text.trim(),'password':password.text,'returnSecureToken':true})).timeout(const Duration(seconds:25));final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode!=200)throw Exception(d['error']?['message']??'Authentication failed');await _savePartnerSession(d['idToken']?.toString(),d['refreshToken']?.toString());if(create){await request('/auth/email/verification',method:'POST',ops:false);verified=false;message='Verify the email Biteway sent, then sign in.';}else await refresh();}
 Future<void> resetPassword()async{if(email.text.trim().isEmpty)throw Exception('Enter your email address first.');final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/accounts:sendOobCode',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'requestType':'PASSWORD_RESET','email':email.text.trim()})).timeout(const Duration(seconds:25));if(r.statusCode!=200){final d=jsonDecode(r.body);throw Exception(d['error']?['message']??'Could not send reset link');}message='If this email is registered, a password reset link has been sent.';}
 Future<void> signInWithGoogle() async {
  if (!bitewayFirebaseReady) throw Exception('Google sign-in is still starting. Please try again in a moment.');
  final account = await GoogleSignIn(serverClientId: '984887748005-d64mafh9lldem67sec8120660dj3el5u.apps.googleusercontent.com').signIn(); if (account == null) return;
  final googleAuth = await account.authentication;
  final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
  final result = await FirebaseAuth.instance.signInWithCredential(credential);
  final googleToken=await result.user?.getIdToken();
  if(googleToken==null)throw Exception('Google sign-in did not return a Firebase ID token.');
  await _savePartnerSession(googleToken,result.user?.refreshToken);
  await refresh();
 }
 Future<void> refresh()async{final r=await request('/restaurants/mine');verified=true;restaurants=r['items']??[];final a=restaurants.where((x)=>x['status']=='approved');restaurantId=a.isEmpty?null:a.first['id'];if(restaurantId!=null){final o=await request('/restaurants/$restaurantId/orders');orders=o['items']??[];final m=await request('/restaurants/$restaurantId/menu');menuItems=[...(m['categories']??[]).expand((x)=>(x['items']??[]) as List),...(m['uncategorized']??[])];}if(restaurants.isEmpty&&!_locationPromptShown&&mounted){_locationPromptShown=true;Future.delayed(const Duration(milliseconds:650),(){if(mounted&&verified&&restaurants.isEmpty)chooseRestaurantLocation();});}if(mounted)setState((){});}
 Future<void> restore() async {
  try{
   token=await store.read(key:'bw_partner_token');
   refreshToken=await store.read(key:'bw_partner_refresh_token');
   if(token!=null){
    try{if(refreshToken!=null)await _refreshPartnerToken();await refresh();}
    catch(_){token=null;refreshToken=null;await store.delete(key:'bw_partner_token');await store.delete(key:'bw_partner_refresh_token');message='Your saved login expired. Please sign in again.';}
   }
  }catch(error){if(mounted)setState(()=>message='Startup recovery: $error');}
  if(mounted)setState((){});
}
 @override void initState(){super.initState();restore();ordersTimer=Timer.periodic(const Duration(seconds:20),(_){if(token!=null&&verified)refresh();});}
Widget _buildTabPage(int index) {
 switch(index) {
 case 1: return ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Restaurant orders',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
  if(orders.isEmpty) const Padding(padding:EdgeInsets.all(18),child:Text('No orders yet. New customer orders will appear here.')),
  for(final o in orders) Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Text('#${o['orderNumber']} · ${o['status']}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17)),Text('₹${((o['totalPaise']??0)/100).toStringAsFixed(2)}'),
   if(o['assignmentStatus']!=null)Text('Delivery partner: ${o['deliveryPartnerName']??'Assigned'} · ${o['assignmentStatus']}'),
   if(o['status']=='ready_for_pickup'&&o['assignmentStatus']==null)const Text('Waiting for an online delivery partner…',style:TextStyle(color:Color(0xFFFFB52E))),
   Wrap(children:[for(final x in ['accepted','preparing','ready_for_pickup'])TextButton(onPressed:busy?null:()=>run(()=>setOrder(o['id'],x)),child:Text(x))])
  ]))),
 ]);
 case 2: return ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Menu management',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
  field('Menu category',category),FilledButton(onPressed:busy?null:()=>run(addCategory),child:const Text('Add category')),
  field('Item name',item),field('Price in ₹',price),field('Category ID (optional)',categoryId),FilledButton(onPressed:busy?null:()=>run(addItem),child:const Text('Add menu item')),
  const Divider(),for(final m in menuItems)SwitchListTile(contentPadding:EdgeInsets.zero,secondary:IconButton(tooltip:'Edit price',onPressed:busy?null:()=>run(()=>editPrice(m)),icon:const Icon(Icons.edit_outlined)),title:Text(m['name']),subtitle:Text('₹${(m['pricePaise']/100).toStringAsFixed(2)}'),value:m['isAvailable']==true,onChanged:busy?null:(v)=>run(()=>setAvailability(m['id'],v))),
 ]);
 case 3: return ListView(padding:const EdgeInsets.all(18),children:[
  const PremiumHero(accent:Color(0xFF11A6A0),icon:Icons.account_balance_wallet_rounded,title:'Restaurant earnings',subtitle:'Revenue and settlement visibility.'),
  const Card(child:Padding(padding:EdgeInsets.all(22),child:Column(children:[Icon(Icons.payments_outlined,size:46),SizedBox(height:10),Text('Settlement reports are not connected yet',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),SizedBox(height:6),Text('Order totals are available in Orders. Net payout, commission and settlement history will appear here after the backend settlement endpoints are added. No estimated payout is shown.',textAlign:TextAlign.center)]))),
 ]);
 default: return ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Restaurant profile',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
  if(restaurantId!=null) Card(child:ListTile(leading:const Icon(Icons.restaurant),title:Text(restaurants.firstWhere((x)=>x['id']==restaurantId,orElse:()=>{'name':'Your restaurant'})['name']),subtitle:Text('Restaurant ID: $restaurantId'))),
  for(final r in restaurants) ListTile(title:Text(r['name']),subtitle:Text('Application status: ${r['status']}')),
  if(restaurantId==null) const Text('Complete your restaurant application to unlock restaurant tools.'),
 ]);
 }
}
 @override void dispose(){ordersTimer?.cancel();super.dispose();}
 Future<void> run(Future<void> Function() f)async{setState(()=>busy=true);final previous=message;try{await f();if(message==previous)message='Done.';}catch(e){message=e.toString();}finally{if(mounted)setState(()=>busy=false);}}
 Future<void> chooseRestaurantLocation()async{final location=await BitewayLocationPicker.show(context);if(location==null)return;address.text=location.addressLine;locality.text=location.locality;city.text=location.city;pin.text=location.postalCode;restaurantLatitude=location.latitude;restaurantLongitude=location.longitude;if(mounted)setState(()=>message='Restaurant map location confirmed.');}
 Future<void> apply()async{if(restaurantLatitude==null||restaurantLongitude==null)throw Exception('Detect and confirm your restaurant location on the map first.');await request('/restaurants/apply',method:'POST',body:{'name':name.text,'phone':phone.text,'email':email.text,'addressLine':address.text,'locality':locality.text,'city':city.text,'state':'Andhra Pradesh','postalCode':pin.text,'latitude':restaurantLatitude,'longitude':restaurantLongitude,'fssaiNumber':fssai.text,'cuisineTypes':['Indian']});await refresh();}
 Future<void> addCategory()async{final created=await request('/restaurants/$restaurantId/menu/categories',method:'POST',body:{'name':category.text.trim()});categoryId.text=created['id'];category.clear();}
 Future<void> addItem()async{await request('/restaurants/$restaurantId/menu/items',method:'POST',body:{'name':item.text,'pricePaise':(double.parse(price.text)*100).round(),'categoryId':categoryId.text.isEmpty?null:categoryId.text});}
 Future<void> setAvailability(String id,bool available)async{await request('/restaurants/$restaurantId/menu/items/$id',method:'PATCH',body:{'isAvailable':available});await refresh();}
 Future<void> editPrice(Map item)async{
  final controller=TextEditingController(text:(item['pricePaise']/100).toStringAsFixed(2));
  final value=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
   title:Text('Update price · ${item['name']}'),
   content:TextField(controller:controller,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Price in ₹',prefixText:'₹')),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,controller.text.trim()),child:const Text('Save'))],
  ));
  final parsed=value==null?null:double.tryParse(value);
  controller.dispose();
  if(value==null)return;
  if(parsed==null||!parsed.isFinite||parsed<1)throw Exception('Enter a valid price of at least ₹1.');
  await request('/restaurants/$restaurantId/menu/items/${item['id']}',method:'PATCH',body:{'pricePaise':(parsed*100).round()});
  await refresh();
 }
  Future<void> setOrder(String id,String status)async{
   final result=await request('/restaurants/$restaurantId/orders/$id/status',method:'POST',body:{'status':status});
   await refresh();
   if(status=='ready_for_pickup'){
    message=(result['autoAssigned']??0)>0
      ?'Order ready. A nearby online delivery partner has been assigned.'
      :'Order ready. Waiting for an approved online delivery partner with fresh GPS.';
   }
  }
 Widget field(String label,TextEditingController c,{bool secret=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:TextField(controller:c,keyboardType:label=='Email'?TextInputType.emailAddress:TextInputType.text,autofillHints:label=='Email'?const [AutofillHints.email]:const [AutofillHints.password],obscureText:secret&&!showPassword,decoration:InputDecoration(labelText:label,prefixIcon:Icon(secret?Icons.lock_outline:Icons.email_outlined),border:const OutlineInputBorder(),suffixIcon:secret?IconButton(onPressed:()=>setState(()=>showPassword=!showPassword),icon:Icon(showPassword?Icons.visibility_off:Icons.visibility)):null)));
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('BITEWAY PARTNER'),actions:[if(token!=null)IconButton(onPressed:()async{token=null;refreshToken=null;verified=false;await store.delete(key:'bw_partner_token');await store.delete(key:'bw_partner_refresh_token');try{await FirebaseAuth.instance.signOut();}catch(_){}try{await GoogleSignIn().signOut();}catch(_){}if(mounted)setState((){});},icon:const Icon(Icons.logout))]),body:IndexedStack(index:(token != null && verified)?selectedTab:0,children:[ListView(padding:const EdgeInsets.all(18),children:[const PremiumHero(accent:Color(0xFF11A6A0),icon:Icons.restaurant_rounded,title:'Your kitchen. Your business.',subtitle:'Menus, orders and growth in one place.'),const Text('Restaurant workspace',style:TextStyle(fontSize:27,fontWeight:FontWeight.bold)),if(message.isNotEmpty)Text(message),
 if(token==null||!verified)...[Card(color:const Color(0xFF192A30),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24)),child:Padding(padding:const EdgeInsets.all(22),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Icon(Icons.restaurant_menu_rounded,size:68,color:Color(0xFF11A6A0)),const SizedBox(height:14),const Text('Welcome to Biteway Partner',textAlign:TextAlign.center,style:TextStyle(fontSize:25,fontWeight:FontWeight.bold)),const SizedBox(height:8),const Text('Sign in to manage your restaurant on Biteway.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white60)),const SizedBox(height:20),field('Email',email),field('Password',password,secret:true),Align(alignment:Alignment.centerRight,child:TextButton(onPressed:busy?null:()=>run(resetPassword),child:const Text('Forgot password?'))),FilledButton(onPressed:busy?null:()=>run(()=>login(false)),child:const Text('Sign in')),OutlinedButton.icon(onPressed:busy?null:()=>run(signInWithGoogle),icon:const Icon(Icons.g_mobiledata),label:const Text('Continue with Google')),TextButton(onPressed:busy?null:()=>run(()=>login(true)),child:const Text('Create partner account'))]))) ]
 else if(restaurantId==null)...[for(final r in restaurants)ListTile(title:Text(r['name']),subtitle:Text('Application: ${r['status']}')),field('Restaurant name',name),field('Phone',phone),field('FSSAI number',fssai),OutlinedButton.icon(onPressed:busy?null:chooseRestaurantLocation,icon:const Icon(Icons.my_location),label:const Text('Detect restaurant location on map')),if(restaurantLatitude!=null)Text('Confirmed map pin: ${restaurantLatitude!.toStringAsFixed(5)}, ${restaurantLongitude!.toStringAsFixed(5)}'),field('Address',address),field('Area / landmark',locality),field('City',city),field('6-digit PIN',pin),FilledButton(onPressed:busy?null:()=>run(apply),child:const Text('Apply to Biteway'))]
 else...[Text('Restaurant ID: $restaurantId'),field('Menu category',category),FilledButton(onPressed:busy?null:()=>run(addCategory),child:const Text('Add category')),field('Item name',item),field('Price in ₹',price),field('Category ID (optional)',categoryId),FilledButton(onPressed:busy?null:()=>run(addItem),child:const Text('Add menu item')),const Divider(),const Text('Menu items · availability',style:TextStyle(fontSize:20)),for(final m in menuItems)SwitchListTile(contentPadding:EdgeInsets.zero,secondary:IconButton(tooltip:'Edit price',onPressed:busy?null:()=>run(()=>editPrice(m)),icon:const Icon(Icons.edit_outlined)),title:Text(m['name']),subtitle:Text('₹${(m['pricePaise']/100).toStringAsFixed(2)}'),value:m['isAvailable']==true,onChanged:busy?null:(v)=>run(()=>setAvailability(m['id'],v))),const Divider(),const Text('Orders',style:TextStyle(fontSize:20)),for(final o in orders)Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('#${o['orderNumber']} · ${o['status']}'),if(o['assignmentStatus']!=null)Text('Delivery partner: ${o['deliveryPartnerName']??'Assigned'} · ${o['assignmentStatus']}'),if(o['status']=='ready_for_pickup'&&o['assignmentStatus']==null)const Text('Waiting for an online delivery partner…',style:TextStyle(color:Color(0xFFFFB52E))),if(o['customerLatitude']!=null&&o['customerLongitude']!=null)Padding(padding:const EdgeInsets.symmetric(vertical:8),child:BitewayTrackingMap(height:180,points:[if(o['restaurantLatitude']!=null&&o['restaurantLongitude']!=null)BitewayMapPoint(latitude:double.parse('${o['restaurantLatitude']}'),longitude:double.parse('${o['restaurantLongitude']}'),color:'#11A6A0',label:'Restaurant'),BitewayMapPoint(latitude:double.parse('${o['customerLatitude']}'),longitude:double.parse('${o['customerLongitude']}'),color:'#FFB52E',label:'Customer'),if(o['deliveryLatitude']!=null&&o['deliveryLongitude']!=null)BitewayMapPoint(latitude:double.parse('${o['deliveryLatitude']}'),longitude:double.parse('${o['deliveryLongitude']}'),color:'#FF5B45',label:'Delivery partner')])),Wrap(children:[for(final x in ['accepted','preparing','ready_for_pickup'])TextButton(onPressed:busy?null:()=>run(()=>setOrder(o['id'],x)),child:Text(x))])])))]
 ]),_buildTabPage(1),_buildTabPage(2),_buildTabPage(3),_buildTabPage(4)]),
 bottomNavigationBar:(token != null && verified)?BitewayBottomNavigation(selectedIndex:selectedTab,onDestinationSelected:(i)=>setState(()=>selectedTab=i),items:const [BitewayNavigationItem(icon:Icons.dashboard,label:'Dashboard'),BitewayNavigationItem(icon:Icons.receipt_long,label:'Orders'),BitewayNavigationItem(icon:Icons.restaurant_menu,label:'Menu'),BitewayNavigationItem(icon:Icons.account_balance_wallet,label:'Earnings'),BitewayNavigationItem(icon:Icons.person,label:'Profile')]) : null);
}
