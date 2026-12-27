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
 static const base='https://restaurant.s-d.us.ci/api/v1',key='AIzaSyCtkO64XulVwFHZpJvhFV2j3yl-mvufkU',store=FlutterSecureStorage();
 String? token,restaurantId;bool verified=false;String message='';bool busy=false,showPassword=false;List restaurants=[],orders=[];
 final email=TextEditingController(),password=TextEditingController(),name=TextEditingController(),phone=TextEditingController(),address=TextEditingController(),city=TextEditingController(),pin=TextEditingController(),fssai=TextEditingController(),category=TextEditingController(),item=TextEditingController(),price=TextEditingController(),categoryId=TextEditingController();
 Future<Map<String,dynamic>> request(String path,{String method='GET',Map<String,dynamic>? body,bool ops=true})async{final headers={'Content-Type':'application/json','Authorization':'Bearer $token'};final uri=Uri.parse(base+(ops?'/ops':'')+path);final r=await(method=='GET'?http.get(uri,headers:headers):http.post(uri,headers:headers,body:jsonEncode(body??{})));final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode<200||r.statusCode>=300)throw Exception(d['error']??'Request failed');return d;}
 Future<void> login(bool create)async{final ep=create?'accounts:signUp':'accounts:signInWithPassword';final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/$ep',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'email':email.text.trim(),'password':password.text,'returnSecureToken':true})).timeout(const Duration(seconds:25));final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode!=200)throw Exception(d['error']?['message']??'Authentication failed');token=d['idToken'];await store.write(key:'bw_partner_token',value:token);if(create){await request('/auth/email/verification',method:'POST',ops:false);verified=false;message='Verify the email Biteway sent, then sign in.';}else await refresh();}
 Future<void> resetPassword()async{if(email.text.trim().isEmpty)throw Exception('Enter your email address first.');final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/accounts:sendOobCode',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'requestType':'PASSWORD_RESET','email':email.text.trim()})).timeout(const Duration(seconds:25));if(r.statusCode!=200){final d=jsonDecode(r.body);throw Exception(d['error']?['message']??'Could not send reset link');}message='If this email is registered, a password reset link has been sent.';}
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
 @override Widget build(BuildContext c)=>Scaffold(
 appBar:AppBar(backgroundColor:const Color(0xFFF8FAFB),foregroundColor:const Color(0xFF17202C),elevation:0,title:const Row(children:[CircleAvatar(backgroundColor:Color(0xFF117F91),child:Text('B',style:TextStyle(color:Colors.white,fontWeight:FontWeight.bold))),SizedBox(width:10),Text('BITEWAY  PARTNER',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:.4))]),actions:[if(token!=null)IconButton(onPressed:()async{token=null;await store.delete(key:'bw_partner_token');setState((){});},icon:const Icon(Icons.logout))]),
 backgroundColor:const Color(0xFFF5F7F9),
 body:token==null||!verified?SafeArea(child:LayoutBuilder(builder:(context,box)=>SingleChildScrollView(padding:const EdgeInsets.fromLTRB(22,18,22,28),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:520),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
   Container(padding:const EdgeInsets.fromLTRB(18,28,18,28),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(22),boxShadow:[BoxShadow(color:Colors.black.withOpacity(.04),blurRadius:18,offset:const Offset(0,8))]),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Row(children:[Container(width:54,height:54,decoration:BoxDecoration(color:const Color(0xFF117F91),borderRadius:BorderRadius.circular(15)),child:const Icon(Icons.storefront_rounded,color:Colors.white,size:30)),const SizedBox(width:12),const Text('BITEWAY',style:TextStyle(color:Color(0xFF17202C),fontSize:25,fontWeight:FontWeight.w900)),const SizedBox(width:10),Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),decoration:BoxDecoration(color:const Color(0xFF117F91),borderRadius:BorderRadius.circular(8)),child:const Text('PARTNER',style:TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:12)))]),
     const SizedBox(height:28),const Text('Welcome Back, Partner',textAlign:TextAlign.center,style:TextStyle(color:Color(0xFF17202C),fontSize:27,fontWeight:FontWeight.w800)),
     const SizedBox(height:8),const Text('Manage orders, menus, and payouts',textAlign:TextAlign.center,style:TextStyle(color:Color(0xFF65707D),fontSize:16)),
     const SizedBox(height:30),const Text('Business Email',style:TextStyle(color:Color(0xFF17202C),fontWeight:FontWeight.w600)),field('Email',email),
     const SizedBox(height:8),const Text('Password',style:TextStyle(color:Color(0xFF17202C),fontWeight:FontWeight.w600)),field('Password',password,secret:true),
     Align(alignment:Alignment.centerRight,child:TextButton(onPressed:busy?null:()=>run(resetPassword),child:const Text('Forgot password?',style:TextStyle(color:Color(0xFF117F91),fontWeight:FontWeight.w600)))),
     CheckboxListTile(contentPadding:EdgeInsets.zero,value:true,onChanged:(_){},controlAffinity:ListTileControlAffinity.leading,activeColor:const Color(0xFF117F91),title:const Text('Remember this device',style:TextStyle(color:Color(0xFF263140)))),
     SizedBox(height:56,child:FilledButton(style:FilledButton.styleFrom(backgroundColor:const Color(0xFF117F91),foregroundColor:Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13))),onPressed:busy?null:()=>run(()=>login(false)),child:const Text('Sign In to Dashboard',style:TextStyle(fontSize:17,fontWeight:FontWeight.bold)))),
     const SizedBox(height:18),const Row(children:[Expanded(child:Divider(color:Color(0xFFE0E4E8))),Padding(padding:EdgeInsets.symmetric(horizontal:12),child:Text('or',style:TextStyle(color:Color(0xFF89919B)))),Expanded(child:Divider(color:Color(0xFFE0E4E8)))]),
     const SizedBox(height:16),OutlinedButton.icon(style:OutlinedButton.styleFrom(foregroundColor:const Color(0xFF17202C),minimumSize:const Size.fromHeight(54),side:const BorderSide(color:Color(0xFFB8C0C8)),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))),onPressed:busy?null:()=>run(signInWithGoogle),icon:const Icon(Icons.g_mobiledata,color:Color(0xFF4285F4),size:30),label:const Text('Continue with Google',style:TextStyle(fontWeight:FontWeight.bold,fontSize:16))),
     const SizedBox(height:26),Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xFFF8FAFB),border:Border.all(color:const Color(0xFFE1E5E9)),borderRadius:BorderRadius.circular(14)),child:Row(children:[const Icon(Icons.edit_square,color:Color(0xFF56616E),size:28),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('New to Biteway?',style:TextStyle(color:Color(0xFF586271))),TextButton(onPressed:busy?null:()=>run(()=>login(true)),style:TextButton.styleFrom(padding:EdgeInsets.zero),child:const Text('Register Your Restaurant',style:TextStyle(color:Color(0xFF17202C),fontWeight:FontWeight.bold,fontSize:17)))]))])),
     const SizedBox(height:20),const Text('Need help? Contact Partner Support through the Biteway help channel.',textAlign:TextAlign.center,style:TextStyle(color:Color(0xFF65707D),height:1.4))
   ]),
   if(message.isNotEmpty)Padding(padding:const EdgeInsets.only(top:14),child:Text(message,textAlign:TextAlign.center,style:const TextStyle(color:Color(0xFF117F91))))
 ])))))):ListView(padding:const EdgeInsets.all(18),children:[
   const PremiumHero(accent:Color(0xFF11A6A0),icon:Icons.restaurant_rounded,title:'Your kitchen. Your business.',subtitle:'Menus, orders and growth in one place.'),
   const Text('Restaurant workspace',style:TextStyle(fontSize:27,fontWeight:FontWeight.bold)),if(message.isNotEmpty)Text(message),
   if(restaurantId==null)...[for(final r in restaurants)ListTile(title:Text(r['name']),subtitle:Text('Application: ${r['status']}')),field('Restaurant name',name),field('Phone',phone),field('FSSAI number',fssai),field('Address',address),field('City',city),field('6-digit PIN',pin),FilledButton(onPressed:busy?null:()=>run(apply),child:const Text('Apply to Biteway'))]
   else...[Text('Restaurant ID: $restaurantId'),field('Menu category',category),FilledButton(onPressed:busy?null:()=>run(addCategory),child:const Text('Add category')),field('Item name',item),field('Price in ₹',price),field('Category ID (optional)',categoryId),FilledButton(onPressed:busy?null:()=>run(addItem),child:const Text('Add menu item')),const Divider(),const Text('Orders',style:TextStyle(fontSize:20)),for(final o in orders)Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('#${o['orderNumber']} · ${o['status']}'),Wrap(children:[for(final x in ['accepted','preparing','ready_for_pickup'])TextButton(onPressed:busy?null:()=>run(()=>setOrder(o['id'],x)),child:Text(x))])])))]
 ]));

}

