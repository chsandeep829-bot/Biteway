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
  runApp(const App());
}
class App extends StatelessWidget{const App({super.key});@override Widget build(BuildContext c)=>MaterialApp(title:'Biteway Admin',theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF101426),useMaterial3:true).copyWith(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF7185FF),brightness:Brightness.dark)),home:const Home());}
class Home extends StatefulWidget{const Home({super.key});@override State<Home> createState()=>_HomeState();}
class _HomeState extends State<Home>{
 static const base='https://admin.s-d.us.ci/api/v1/ops',key='AIzaSyCtkO64XulVwFHZpJvhFV2j3yl-mvufkU',store=FlutterSecureStorage();
 String? token;String message='';bool busy=false,showPassword=false;Map overview={};List restaurants=[],partners=[],orders=[];
 final email=TextEditingController(),password=TextEditingController(),partnerId=TextEditingController();
 Future<Map<String,dynamic>> api(String path,{String method='GET',Map<String,dynamic>? body})async{final h={'Content-Type':'application/json','Authorization':'Bearer $token'};final u=Uri.parse(base+path);final r=await(method=='GET'?http.get(u,headers:h):http.post(u,headers:h,body:jsonEncode(body??{})));final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode<200||r.statusCode>=300)throw Exception(d['error']??'Request failed');return d;}
 Future<void> login()async{final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/accounts:signInWithPassword',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'email':email.text.trim(),'password':password.text,'returnSecureToken':true})).timeout(const Duration(seconds:25));final d=jsonDecode(r.body);if(r.statusCode!=200)throw Exception(d['error']['message']);if((d['email']??'').toString().trim().toLowerCase()!='chsandeep829@gmail.com')throw Exception('This app is private. Only chsandeep829@gmail.com is authorized.');token=d['idToken'];await store.write(key:'bw_admin_token',value:token);await refresh();}
 Future<void> loginWithGoogle() async {
  final account = await GoogleSignIn().signIn(); if (account == null) return;
  final googleAuth = await account.authentication;
  final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
  final result = await FirebaseAuth.instance.signInWithCredential(credential);
  final userEmail = (result.user?.email ?? '').trim().toLowerCase();
  if (userEmail != 'chsandeep829@gmail.com') {
    await FirebaseAuth.instance.signOut();
    await GoogleSignIn().signOut();
    throw Exception('This app is private. Only chsandeep829@gmail.com is authorized.');
  }
  token = await result.user?.getIdToken();
  if (token == null) throw Exception('Google sign-in did not return a Firebase ID token.');
  await store.write(key: 'bw_admin_token', value: token);
  await refresh();
 }
 Future<void> refresh()async{final a=await api('/admin/overview'),b=await api('/admin/restaurants'),c=await api('/admin/delivery'),d=await api('/admin/orders');overview=a;restaurants=b['items']??[];partners=c['items']??[];orders=d['items']??[];if(mounted)setState((){});}
 Future<void> restore()async{token=await store.read(key:'bw_admin_token');if(token!=null){try{await refresh();}catch(_){token=null;await store.delete(key:'bw_admin_token');}}if(mounted)setState((){});}
 @override void initState(){super.initState();restore();}
 Future<void> act(Future<void> Function() fn)async{setState(()=>busy=true);try{await fn();message='Updated.';}catch(e){message=e.toString();}finally{if(mounted)setState(()=>busy=false);}}
 Future<void> decision(String path,String status)async{await api(path,method:'POST',body:{'status':status});await refresh();}
 Widget field(String label,TextEditingController c,{bool secret=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:7),child:TextField(controller:c,keyboardType:secret?TextInputType.text:TextInputType.emailAddress,autofillHints:secret?const [AutofillHints.password]:const [AutofillHints.username],obscureText:secret&&!showPassword,decoration:InputDecoration(labelText:label,prefixIcon:Icon(secret?Icons.lock_outline:Icons.admin_panel_settings_outlined),border:const OutlineInputBorder(),suffixIcon:secret?IconButton(onPressed:()=>setState(()=>showPassword=!showPassword),icon:Icon(showPassword?Icons.visibility_off:Icons.visibility)):null)));
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('BITEWAY ADMIN'),actions:[if(token!=null)IconButton(onPressed:()async{token=null;await store.delete(key:'bw_admin_token');setState((){});},icon:const Icon(Icons.logout))]),body:ListView(padding:const EdgeInsets.all(16),children:[const Text('Operations control centre',style:TextStyle(fontSize:26)),if(message.isNotEmpty)Text(message),
 if(token==null)...[Card(color:const Color(0xFF202941),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24)),child:Padding(padding:const EdgeInsets.all(22),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Icon(Icons.space_dashboard_rounded,size:68,color:Color(0xFF7185FF)),const SizedBox(height:14),const Text('Welcome back, Admin',textAlign:TextAlign.center,style:TextStyle(fontSize:25,fontWeight:FontWeight.bold)),const SizedBox(height:8),const Text('Sign in to manage Biteway operations.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white60)),const SizedBox(height:18),field('Admin email',email),field('Password',password,secret:true),FilledButton(onPressed:busy?null:()=>act(login),child:const Text('Sign in')),OutlinedButton.icon(onPressed:busy?null:()=>act(loginWithGoogle),icon:const Icon(Icons.g_mobiledata),label:const Text('Continue with Google'))])))]
 else...[
 Wrap(children:overview.entries.map((e)=>Chip(label:Text('${e.key}: ${e.value}'))).toList()),
 const Text('Restaurant approvals'),for(final r in restaurants.where((x)=>x['status']=='pending'))ListTile(title:Text(r['name']),subtitle:Text(r['city']),trailing:Wrap(children:[IconButton(onPressed:()=>act(()=>decision('/admin/restaurants/${r['id']}/decision','approved')),icon:const Icon(Icons.check)),IconButton(onPressed:()=>act(()=>decision('/admin/restaurants/${r['id']}/decision','rejected')),icon:const Icon(Icons.close))])),
 const Text('Delivery approvals'),for(final p in partners.where((x)=>x['status']=='pending'))ListTile(title:Text(p['fullName']),subtitle:Text(p['phone']),trailing:Wrap(children:[IconButton(onPressed:()=>act(()=>decision('/admin/delivery/${p['userId']}/decision','approved')),icon:const Icon(Icons.check)),IconButton(onPressed:()=>act(()=>decision('/admin/delivery/${p['userId']}/decision','rejected')),icon:const Icon(Icons.close))])),
 const Text('Orders'),field('Approved online partner user ID',partnerId),for(final o in orders)ListTile(title:Text('#${o['orderNumber']} · ${o['restaurantName']}'),subtitle:Text(o['status']),trailing:o['status']=='ready_for_pickup'?IconButton(onPressed:()=>act(()async{await api('/admin/orders/${o['id']}/assign',method:'POST',body:{'deliveryPartnerId':partnerId.text});await refresh();}),icon:const Icon(Icons.local_shipping)):null)
 ]]));
}
