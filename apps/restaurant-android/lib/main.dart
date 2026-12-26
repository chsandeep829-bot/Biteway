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
  runApp(const PartnerApp());
}
class PartnerApp extends StatelessWidget{const PartnerApp({super.key});@override Widget build(BuildContext c)=>MaterialApp(title:'Biteway Partner',debugShowCheckedModeBanner:false,theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF101C21),useMaterial3:true).copyWith(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF11A6A0),brightness:Brightness.dark)),home:const PartnerHome());}
class PartnerHome extends StatefulWidget{const PartnerHome({super.key});@override State<PartnerHome> createState()=>_PartnerHomeState();}
class _PartnerHomeState extends State<PartnerHome>{
 static const base='https://restaurant.s-d.us.ci/api/v1',key='AIzaSyCtkO64XulVwFHZpJvhFV2j3yl-mvufkU',store=FlutterSecureStorage();
 String? token,restaurantId;bool verified=false;String message='';bool busy=false,showPassword=false;List restaurants=[],orders=[];
 final email=TextEditingController(),password=TextEditingController(),name=TextEditingController(),phone=TextEditingController(),address=TextEditingController(),city=TextEditingController(),pin=TextEditingController(),fssai=TextEditingController(),category=TextEditingController(),item=TextEditingController(),price=TextEditingController(),categoryId=TextEditingController();
 Future<Map<String,dynamic>> request(String path,{String method='GET',Map<String,dynamic>? body,bool ops=true})async{final headers={'Content-Type':'application/json','Authorization':'Bearer $token'};final uri=Uri.parse(base+(ops?'/ops':'')+path);final r=await(method=='GET'?http.get(uri,headers:headers):http.post(uri,headers:headers,body:jsonEncode(body??{})));final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode<200||r.statusCode>=300)throw Exception(d['error']??'Request failed');return d;}
 Future<void> login(bool create)async{final ep=create?'accounts:signUp':'accounts:signInWithPassword';final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/$ep',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'email':email.text.trim(),'password':password.text,'returnSecureToken':true})).timeout(const Duration(seconds:25));final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode!=200)throw Exception(d['error']?['message']??'Authentication failed');token=d['idToken'];await store.write(key:'bw_partner_token',value:token);if(create){await request('/auth/email/verification',method:'POST',ops:false);verified=false;message='Verify the email Biteway sent, then sign in.';}else await refresh();}
 Future<void> signInWithGoogle() async {
  final account = await GoogleSignIn().signIn(); if (account == null) return;
  final googleAuth = await account.authentication;
  final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
  final result = await FirebaseAuth.instance.signInWithCredential(credential);
  token = await result.user?.getIdToken();
  if (token == null) throw Exception('Google sign-in did not return a Firebase ID token.');
  await store.write(key: 'bw_partner_token', value: token);
  await refresh();
 }
 Future<void> refresh()async{final r=await request('/restaurants/mine');verified=true;restaurants=r['items']??[];final a=restaurants.where((x)=>x['status']=='approved');restaurantId=a.isEmpty?null:a.first['id'];if(restaurantId!=null){final o=await request('/restaurants/$restaurantId/orders');orders=o['items']??[];}if(mounted)setState((){});}
 Future<void> restore()async{token=await store.read(key:'bw_partner_token');if(token!=null){try{await refresh();}catch(_){token=null;await store.delete(key:'bw_partner_token');}}if(mounted)setState((){});}
 @override void initState(){super.initState();restore();}
 Future<void> run(Future<void> Function() f)async{setState(()=>busy=true);try{await f();message='Done.';}catch(e){message=e.toString();}finally{if(mounted)setState(()=>busy=false);}}
 Future<void> apply()async{await request('/restaurants/apply',method:'POST',body:{'name':name.text,'phone':phone.text,'email':email.text,'addressLine':address.text,'city':city.text,'state':'Andhra Pradesh','postalCode':pin.text,'fssaiNumber':fssai.text,'cuisineTypes':['Indian']});await refresh();}
 Future<void> addCategory()async{await request('/restaurants/$restaurantId/menu/categories',method:'POST',body:{'name':category.text});}
 Future<void> addItem()async{await request('/restaurants/$restaurantId/menu/items',method:'POST',body:{'name':item.text,'pricePaise':(double.parse(price.text)*100).round(),'categoryId':categoryId.text.isEmpty?null:categoryId.text});}
 Future<void> setOrder(String id,String status)async{await request('/restaurants/$restaurantId/orders/$id/status',method:'POST',body:{'status':status});await refresh();}
 Widget field(String label,TextEditingController c,{bool secret=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:TextField(controller:c,keyboardType:label=='Email'?TextInputType.emailAddress:TextInputType.text,autofillHints:label=='Email'?const [AutofillHints.email]:const [AutofillHints.password],obscureText:secret&&!showPassword,decoration:InputDecoration(labelText:label,prefixIcon:Icon(secret?Icons.lock_outline:Icons.email_outlined),border:const OutlineInputBorder(),suffixIcon:secret?IconButton(onPressed:()=>setState(()=>showPassword=!showPassword),icon:Icon(showPassword?Icons.visibility_off:Icons.visibility)):null)));
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('BITEWAY PARTNER'),actions:[if(token!=null)IconButton(onPressed:()async{token=null;await store.delete(key:'bw_partner_token');setState((){});},icon:const Icon(Icons.logout))]),body:ListView(padding:const EdgeInsets.all(18),children:[const Text('Restaurant workspace',style:TextStyle(fontSize:27,fontWeight:FontWeight.bold)),if(message.isNotEmpty)Text(message),
 if(token==null||!verified)...[Card(color:const Color(0xFF192A30),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24)),child:Padding(padding:const EdgeInsets.all(22),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Icon(Icons.restaurant_menu_rounded,size:68,color:Color(0xFF11A6A0)),const SizedBox(height:14),const Text('Welcome to Biteway Partner',textAlign:TextAlign.center,style:TextStyle(fontSize:25,fontWeight:FontWeight.bold)),const SizedBox(height:8),const Text('Sign in to manage your restaurant on Biteway.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white60)),const SizedBox(height:20),field('Email',email),field('Password',password,secret:true),FilledButton(onPressed:busy?null:()=>run(()=>login(false)),child:const Text('Sign in')),OutlinedButton.icon(onPressed:busy?null:()=>run(signInWithGoogle),icon:const Icon(Icons.g_mobiledata),label:const Text('Continue with Google')),TextButton(onPressed:busy?null:()=>run(()=>login(true)),child:const Text('Create partner account'))]))) ]
 else if(restaurantId==null)...[for(final r in restaurants)ListTile(title:Text(r['name']),subtitle:Text('Application: ${r['status']}')),field('Restaurant name',name),field('Phone',phone),field('FSSAI number',fssai),field('Address',address),field('City',city),field('6-digit PIN',pin),FilledButton(onPressed:busy?null:()=>run(apply),child:const Text('Apply to Biteway'))]
 else...[Text('Restaurant ID: $restaurantId'),field('Menu category',category),FilledButton(onPressed:busy?null:()=>run(addCategory),child:const Text('Add category')),field('Item name',item),field('Price in ₹',price),field('Category ID (optional)',categoryId),FilledButton(onPressed:busy?null:()=>run(addItem),child:const Text('Add menu item')),const Divider(),const Text('Orders',style:TextStyle(fontSize:20)),for(final o in orders)Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('#${o['orderNumber']} · ${o['status']}'),Wrap(children:[for(final x in ['accepted','preparing','ready_for_pickup'])TextButton(onPressed:busy?null:()=>run(()=>setOrder(o['id'],x)),child:Text(x))])])))]
 ]));
}
