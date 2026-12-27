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

class _AdminGridPainter extends CustomPainter{
 @override void paint(Canvas canvas,Size size){final p=Paint()..color=const Color(0xFF26364B)..strokeWidth=1;for(double x=0;x<size.width;x+=28){canvas.drawLine(Offset(x,0),Offset(x,size.height),p);}for(double y=0;y<size.height;y+=28){canvas.drawLine(Offset(0,y),Offset(size.width,y),p);}}
 @override bool shouldRepaint(covariant CustomPainter oldDelegate)=>false;
}
class Home extends StatefulWidget{const Home({super.key});@override State<Home> createState()=>_HomeState();}
class _HomeState extends State<Home>{
 static const base='https://admin.s-d.us.ci/api/v1/ops',key='AIzaSyCtkO64XulVwFHZpJvhFV2j3yl-mvufkU',store=FlutterSecureStorage();
 String? token;String message='';bool busy=false,showPassword=false;Map overview={};List restaurants=[],partners=[],orders=[];
 final email=TextEditingController(),password=TextEditingController(),partnerId=TextEditingController();
 Future<Map<String,dynamic>> api(String path,{String method='GET',Map<String,dynamic>? body})async{final h={'Content-Type':'application/json','Authorization':'Bearer $token'};final u=Uri.parse(base+path);final r=await(method=='GET'?http.get(u,headers:h):http.post(u,headers:h,body:jsonEncode(body??{})));final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode<200||r.statusCode>=300)throw Exception(d['error']??'Request failed');return d;}
 static const allowedAdminEmail='chsandeep829@gmail.com';
 Future<void> login()async{
  final credential=await FirebaseAuth.instance.signInWithEmailAndPassword(email:email.text.trim(),password:password.text);
  final user=credential.user;
  if(user==null)throw Exception('Sign-in failed. Please try again.');
  if(user.email?.trim().toLowerCase()!=allowedAdminEmail){await FirebaseAuth.instance.signOut();throw Exception('This account is not authorized to access the admin portal.');}
  if(!user.emailVerified){await FirebaseAuth.instance.signOut();throw Exception('Please verify your email using the link sent to your inbox, then sign in again.');}
  token=await user.getIdToken();
  if(token==null)throw Exception('Could not create a secure session. Please try again.');
  await store.write(key:'bw_admin_token',value:token);await refresh();
 }
 Future<void> resetPassword()async{
  final address=email.text.trim();
  if(address.isEmpty)throw Exception('Enter your email address first.');
  await FirebaseAuth.instance.sendPasswordResetEmail(email:address);
  message='If the account is registered, a password reset link has been sent to its inbox.';
 }
 Future<void> loginWithGoogle() async {
  final account = await GoogleSignIn().signIn(); if (account == null) return;
  final googleAuth = await account.authentication;
  final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
  final result = await FirebaseAuth.instance.signInWithCredential(credential);
  final userEmail = (result.user?.email ?? '').trim().toLowerCase();
  if (userEmail != 'chsandeep829@gmail.com') {
    await FirebaseAuth.instance.signOut();
    await GoogleSignIn().signOut();
    throw Exception('This account is not authorized to access the admin portal.');
  }
  token = await result.user?.getIdToken();
  if (token == null) throw Exception('Google sign-in did not return a Firebase ID token.');
  await store.write(key: 'bw_admin_token', value: token);
  await refresh();
 }
 Future<void> refresh()async{final a=await api('/admin/overview'),b=await api('/admin/restaurants'),c=await api('/admin/delivery'),d=await api('/admin/orders');overview=a;restaurants=b['items']??[];partners=c['items']??[];orders=d['items']??[];if(mounted)setState((){});}
 Future<void> restore()async{token=await store.read(key:'bw_admin_token');if(token!=null){try{await refresh();}catch(_){token=null;await store.delete(key:'bw_admin_token');}}if(mounted)setState((){});}
 @override void initState(){super.initState();restore();}
 Future<void> act(Future<void> Function() fn)async{setState(() { busy = true; message = ''; });try{await fn();if(message.isEmpty)message='Updated.';}catch(e){message=e.toString().replaceFirst('Exception: ','');}finally{if(mounted)setState(()=>busy=false);}}
 Future<void> decision(String path,String status)async{await api(path,method:'POST',body:{'status':status});await refresh();}
 Widget _adminLoginPanel()=>Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(color:const Color(0xFF1D2939),borderRadius:BorderRadius.circular(22),border:Border.all(color:const Color(0xFF354357)),boxShadow:[BoxShadow(color:Colors.black.withOpacity(.25),blurRadius:26,offset:const Offset(0,14))]),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
   Row(children:[const Icon(Icons.shield_moon_outlined,color:Color(0xFF899BFF),size:28),const SizedBox(width:10),const Expanded(child:Text('Biteway Control Center',style:TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:20))),Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:5),decoration:BoxDecoration(color:const Color(0xFF354357),borderRadius:BorderRadius.circular(20)),child:const Text('ADMIN PORTAL',style:TextStyle(color:Color(0xFFCBD4E3),fontSize:10,fontWeight:FontWeight.bold)))]),
   const SizedBox(height:8),const Text('Sign in to access central operations and management.',style:TextStyle(color:Color(0xFF9AA8BA))),const SizedBox(height:22),
   field('Work email address',email),field('Password',password,secret:true),
   Align(alignment:Alignment.centerRight,child:TextButton(onPressed:busy?null:()=>act(resetPassword),child:const Text('Forgot password?',style:TextStyle(color:Color(0xFF9BAEFF))))),
   SizedBox(height:50,child:FilledButton(style:FilledButton.styleFrom(backgroundColor:const Color(0xFF5865E8),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10))),onPressed:busy?null:()=>act(login),child:const Text('Sign In to Dashboard'))),
   const SizedBox(height:12),OutlinedButton.icon(style:OutlinedButton.styleFrom(foregroundColor:Colors.white,backgroundColor:const Color(0xFF29384A),side:const BorderSide(color:Color(0xFF405168)),minimumSize:const Size.fromHeight(48)),onPressed:busy?null:()=>act(loginWithGoogle),icon:const Icon(Icons.g_mobiledata,color:Color(0xFF4285F4),size:28),label:const Text('Sign in with Google Workspace')),
   const SizedBox(height:16),Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFF392B35),border:Border.all(color:const Color(0xFF71414B)),borderRadius:BorderRadius.circular(10)),child:const Row(children:[Icon(Icons.lock_outline,color:Color(0xFFFF8585)),SizedBox(width:9),Expanded(child:Text('Restricted access · Authorized personnel only. Access attempts are securely logged.',style:TextStyle(color:Color(0xFFE5A0A0),fontSize:12)))])),
   if(message.isNotEmpty)Padding(padding:const EdgeInsets.only(top:12),child:Text(message,style:const TextStyle(color:Color(0xFFFFA0A0))))
 ]);
 Widget _adminOperationsArt()=>Container(height:270,padding:const EdgeInsets.all(18),decoration:BoxDecoration(color:const Color(0xFF121D30),borderRadius:BorderRadius.circular(22),border:Border.all(color:const Color(0xFF293A55))),child:Stack(children:[
   Positioned.fill(child:CustomPaint(painter:_AdminGridPainter())),
   Align(alignment:Alignment.center,child:Icon(Icons.route_rounded,size:150,color:const Color(0xFF8294FF).withOpacity(.35))),
   Positioned(left:8,top:10,child:_adminMiniCard(Icons.receipt_long,'Order volume')),
   Positioned(right:4,top:46,child:_adminMiniCard(Icons.local_shipping,'Fleet status')),
   Positioned(left:14,bottom:12,child:_adminMiniCard(Icons.storefront,'Active restaurants')),
   Positioned(right:0,bottom:8,child:_adminMiniCard(Icons.bar_chart,'Revenue'))
 ]));
 Widget _adminMiniCard(IconData icon,String label)=>Container(width:132,padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:const Color(0xFF26364B),borderRadius:BorderRadius.circular(10),border:Border.all(color:const Color(0xFF40516B))),child:Row(children:[Icon(icon,color:const Color(0xFF9BAEFF),size:17),const SizedBox(width:7),Expanded(child:Text(label,style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w600)))]));
 Widget field(String label,TextEditingController c,{bool secret=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:7),child:TextField(controller:c,keyboardType:secret?TextInputType.text:TextInputType.emailAddress,autofillHints:secret?const [AutofillHints.password]:const [AutofillHints.username],obscureText:secret&&!showPassword,decoration:InputDecoration(labelText:label,prefixIcon:Icon(secret?Icons.lock_outline:Icons.admin_panel_settings_outlined),border:const OutlineInputBorder(),suffixIcon:secret?IconButton(onPressed:()=>setState(()=>showPassword=!showPassword),icon:Icon(showPassword?Icons.visibility_off:Icons.visibility)):null)));
 @override Widget build(BuildContext c)=>Scaffold(
 backgroundColor:const Color(0xFF0E1422),
 appBar:AppBar(backgroundColor:const Color(0xFF0E1422),foregroundColor:Colors.white,elevation:0,title:const Text('BITEWAY CONTROL CENTER',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:.8,fontSize:15)),actions:[if(token!=null)IconButton(onPressed:()async{token=null;await store.delete(key:'bw_admin_token');setState((){});},icon:const Icon(Icons.logout))]),
 body:token==null?SafeArea(child:LayoutBuilder(builder:(context,box)=>SingleChildScrollView(padding:const EdgeInsets.all(20),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:920),child:box.maxWidth>700?Row(crossAxisAlignment:CrossAxisAlignment.center,children:[Expanded(child:_adminLoginPanel()),const SizedBox(width:28),Expanded(child:_adminOperationsArt())]):Column(children:[_adminLoginPanel(),const SizedBox(height:24),_adminOperationsArt()]))))))
 :ListView(padding:const EdgeInsets.all(16),children:[
   Wrap(children:overview.entries.map((e)=>Chip(label:Text('${e.key}: ${e.value}'))).toList()),
   const Text('Restaurant approvals'),for(final r in restaurants.where((x)=>x['status']=='pending'))ListTile(title:Text(r['name']),subtitle:Text(r['city']),trailing:Wrap(children:[IconButton(onPressed:()=>act(()=>decision('/admin/restaurants/${r['id']}/decision','approved')),icon:const Icon(Icons.check)),IconButton(onPressed:()=>act(()=>decision('/admin/restaurants/${r['id']}/decision','rejected')),icon:const Icon(Icons.close))])),
   const Text('Delivery approvals'),for(final p in partners.where((x)=>x['status']=='pending'))ListTile(title:Text(p['fullName']),subtitle:Text(p['phone']),trailing:Wrap(children:[IconButton(onPressed:()=>act(()=>decision('/admin/delivery/${p['userId']}/decision','approved')),icon:const Icon(Icons.check)),IconButton(onPressed:()=>act(()=>decision('/admin/delivery/${p['userId']}/decision','rejected')),icon:const Icon(Icons.close))])),
   const Text('Orders'),field('Approved online partner user ID',partnerId),for(final o in orders)ListTile(title:Text('#${o['orderNumber']} · ${o['restaurantName']}'),subtitle:Text(o['status']),trailing:o['status']=='ready_for_pickup'?IconButton(onPressed:()=>act(()async{await api('/admin/orders/${o['id']}/assign',method:'POST',body:{'deliveryPartnerId':partnerId.text});await refresh();}),icon:const Icon(Icons.local_shipping)):null)
 ]);

}
