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
  runApp(const BitewayDeliveryApp());
}
class BitewayDeliveryApp extends StatelessWidget{
 const BitewayDeliveryApp({super.key});
 @override Widget build(BuildContext context)=>MaterialApp(title:'Biteway Delivery',debugShowCheckedModeBanner:false,
 theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF111827),colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFFFFB52E),brightness:Brightness.dark),useMaterial3:true,splashFactory:InkRipple.splashFactory,splashColor:Color(0xFFFFB52E).withOpacity(.24),highlightColor:Color(0xFFFFB52E).withOpacity(.10)),home:const DeliveryHomePage());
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

class DeliveryHomePage extends StatefulWidget{const DeliveryHomePage({super.key});@override State<DeliveryHomePage> createState()=>_DeliveryHomePageState();}
class _DeliveryHomePageState extends State<DeliveryHomePage>{
 static const api='https://delivery.s-d.us.ci/api/v1',key='AIzaSyCtkO64XulVwFHZpJvhFV2j3yl-mvufkU',storage=FlutterSecureStorage();
 String? token,email;bool verified=false;String notice='';bool busy=false,showPassword=false;Map? profile;List jobs=[];
 final emailC=TextEditingController(),passwordC=TextEditingController(),name=TextEditingController(),phone=TextEditingController(),vehicleNo=TextEditingController();
 String vehicle='bike', selectedLanguage='English'; bool rememberShift=true;
 Future<Map<String,dynamic>> request(String path,{String method='GET',Map<String,dynamic>? body,bool auth=true})async{
  final h=<String,String>{'Content-Type':'application/json'};if(auth&&token!=null)h['Authorization']='Bearer $token';
  final u=Uri.parse('$api$path');final r=await(method=='GET'?http.get(u,headers:h):http.post(u,headers:h,body:jsonEncode(body??{})));
  final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode<200||r.statusCode>=300)throw Exception(d['error']??'Request failed');return d;
 }
 @override void initState(){super.initState();restore();}
 Future<void> restore()async{token=await storage.read(key:'biteway_delivery_token');if(token!=null){try{await refresh();}catch(_){token=null;await storage.delete(key:'biteway_delivery_token');}}if(mounted)setState((){});}
 Future<void> authenticate(bool register)async{
  final endpoint=register?'accounts:signUp':'accounts:signInWithPassword';
  final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/$endpoint',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'email':emailC.text.trim(),'password':passwordC.text,'returnSecureToken':true})).timeout(const Duration(seconds:25));
  final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode!=200)throw Exception(d['error']?['message']??'Sign in failed');
  token=d['idToken'];email=emailC.text.trim();await storage.write(key:'biteway_delivery_token',value:token);
  if(register){verified=false;await request('/auth/email/verification',method:'POST');setState(()=>notice='Account created. Verify your email using the link sent by Biteway, then sign in.');}
  else{await refresh();}
 }
 Future<void> resetPassword()async{if(emailC.text.trim().isEmpty)throw Exception('Enter your email address first.');final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/accounts:sendOobCode',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'requestType':'PASSWORD_RESET','email':emailC.text.trim()})).timeout(const Duration(seconds:25));if(r.statusCode!=200){final d=jsonDecode(r.body);throw Exception(d['error']?['message']??'Could not send reset link');}notice='If this email is registered, a password reset link has been sent.';}
 Future<void> signInWithGoogle() async {
  final account = await GoogleSignIn().signIn(); if (account == null) return;
  final googleAuth = await account.authentication;
  final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
  final result = await FirebaseAuth.instance.signInWithCredential(credential);
  token = await result.user?.getIdToken();
  if (token == null) throw Exception('Google sign-in did not return a Firebase ID token.');
  email = result.user?.email;
  await storage.write(key: 'biteway_delivery_token', value: token);
  await refresh();
 }
 Future<void> refresh()async{await request('/auth/me');verified=true;final p=await request('/ops/delivery/me');final j=await request('/ops/delivery/jobs');profile=p['profile'];jobs=j['items']??[];if(mounted)setState((){});}
 Future<void> run(Future<void> Function() fn)async{setState(()=>busy=true);try{await fn();setState(()=>notice='Updated successfully.');}catch(e){setState(()=>notice=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
 Future<void> apply()async{await request('/ops/delivery/apply',method:'POST',body:{'fullName':name.text.trim(),'phone':phone.text.trim(),'vehicleType':vehicle,'vehicleNumber':vehicleNo.text.trim()});await refresh();}
 Future<void> online(bool value)async{await request('/ops/delivery/online',method:'POST',body:{'online':value});await refresh();}
 Future<void> updateJob(String id,String status)async{await request('/ops/delivery/jobs/$id/status',method:'POST',body:{'status':status});await refresh();}
 void loginDialog(){showDialog(context:context,builder:(ctx)=>AlertDialog(title:const Text('Delivery partner sign in'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:emailC,decoration:const InputDecoration(labelText:'Email')),TextField(controller:passwordC,obscureText:true,decoration:const InputDecoration(labelText:'Password'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),TextButton(onPressed:()async{try{await authenticate(true);if(ctx.mounted)Navigator.pop(ctx);}catch(e){setState(()=>notice=e.toString());}},child:const Text('Register')),FilledButton(onPressed:()async{try{await authenticate(false);if(ctx.mounted)Navigator.pop(ctx);}catch(e){setState(()=>notice=e.toString());}},child:const Text('Sign in'))]));}
 Widget input(String label,TextEditingController c,{bool secret=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:TextField(controller:c,keyboardType:label.toLowerCase().contains('email')?TextInputType.emailAddress:TextInputType.text,autofillHints:secret?const [AutofillHints.password]:const [AutofillHints.email],obscureText:secret&&!showPassword,decoration:InputDecoration(labelText:label,prefixIcon:Icon(secret?Icons.lock_outline:Icons.email_outlined),border:const OutlineInputBorder(),suffixIcon:secret?IconButton(onPressed:()=>setState(()=>showPassword=!showPassword),icon:Icon(showPassword?Icons.visibility_off:Icons.visibility)):null)));
 @override Widget build(BuildContext context)=>Scaffold(
 appBar:AppBar(backgroundColor:const Color(0xFF111827),foregroundColor:Colors.white,elevation:0,title:const Text('BITEWAY DELIVERY',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.2)),actions:[if(token!=null)IconButton(onPressed:()async{token=null;verified=false;profile=null;jobs=[];await storage.delete(key:'biteway_delivery_token');setState((){});},icon:const Icon(Icons.logout))]),
 backgroundColor:const Color(0xFF111827),
 body:token==null||!verified?SafeArea(child:LayoutBuilder(builder:(context,box)=>SingleChildScrollView(padding:const EdgeInsets.fromLTRB(22,14,22,24),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
   Align(alignment:Alignment.centerRight,child:Wrap(spacing:8,children:[for(final lang in ['English','తెలుగు','हिंदी'])ChoiceChip(label:Text(lang),selected:selectedLanguage==lang,selectedColor:const Color(0xFFFFB52E),backgroundColor:const Color(0xFF1C2637),labelStyle:TextStyle(color:selectedLanguage==lang?const Color(0xFF111827):Colors.white),onSelected:(_)=>setState(()=>selectedLanguage=lang))])),
   const SizedBox(height:24),
   SizedBox(height:box.maxHeight*.25,child:Row(children:[
     Expanded(flex:4,child:Container(decoration:BoxDecoration(color:const Color(0xFF1C2637),borderRadius:BorderRadius.circular(28)),child:const Center(child:Icon(Icons.delivery_dining_rounded,size:118,color:Color(0xFFFFB52E))))),
     const SizedBox(width:16),const Expanded(flex:6,child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Biteway Delivery Partner',style:TextStyle(color:Color(0xFFFFC247),fontSize:26,fontWeight:FontWeight.w900,height:1.1)),SizedBox(height:10),Text('Deliver & Earn Daily',style:TextStyle(color:Color(0xFFADB6C4),fontSize:17))]))
   ])),
   const SizedBox(height:22),
   if(notice.isNotEmpty)Padding(padding:const EdgeInsets.only(bottom:12),child:Text(notice,textAlign:TextAlign.center,style:const TextStyle(color:Color(0xFFFF9A70)))),
   OutlinedButton.icon(onPressed:busy?null:()=>run(signInWithGoogle),style:OutlinedButton.styleFrom(backgroundColor:Colors.white,foregroundColor:const Color(0xFF111827),minimumSize:const Size.fromHeight(58),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),icon:const Icon(Icons.g_mobiledata,color:Color(0xFF4285F4),size:30),label:const Text('Continue with Google',style:TextStyle(fontSize:17,fontWeight:FontWeight.bold))),
   const SizedBox(height:18),const Row(children:[Expanded(child:Divider(color:Color(0xFF465160))),Padding(padding:EdgeInsets.symmetric(horizontal:12),child:Text('or sign in with email',style:TextStyle(color:Color(0xFFB9AF78)))),Expanded(child:Divider(color:Color(0xFF465160)))]),
   const SizedBox(height:16),const Text('Email Address',style:TextStyle(color:Colors.white,fontWeight:FontWeight.w600)),const SizedBox(height:7),input('Enter partner email',emailC),
   const SizedBox(height:10),const Text('Password',style:TextStyle(color:Colors.white,fontWeight:FontWeight.w600)),input('Password',passwordC,secret:true),
   Align(alignment:Alignment.centerRight,child:TextButton(onPressed:busy?null:()=>run(resetPassword),child:const Text('Forgot Password?',style:TextStyle(color:Color(0xFFFFC247),decoration:TextDecoration.underline)))),
   CheckboxListTile(contentPadding:EdgeInsets.zero,value:rememberShift,onChanged:(v)=>setState(()=>rememberShift=v??false),title:const Text('Keep me logged in for my shift',style:TextStyle(color:Colors.white)),controlAffinity:ListTileControlAffinity.leading,activeColor:const Color(0xFFFFB52E)),
   const SizedBox(height:8),SizedBox(height:58,child:FilledButton(style:FilledButton.styleFrom(backgroundColor:const Color(0xFFFFA500),foregroundColor:const Color(0xFF111827),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),onPressed:busy?null:()=>run(()=>authenticate(false)),child:const Text('SIGN IN   ›',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)))),
   const SizedBox(height:20),
   Container(
     padding:const EdgeInsets.all(16),
     decoration:BoxDecoration(color:const Color(0xFF1D2939),borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0xFF39485B))),
     child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       const Text('Not a partner yet?',style:TextStyle(fontSize:17,fontWeight:FontWeight.bold,color:Colors.white)),
       const SizedBox(height:12),
       FilledButton(
         style:FilledButton.styleFrom(backgroundColor:const Color(0xFFB7E84A),foregroundColor:const Color(0xFF142018),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))),
         onPressed:busy?null:()=>run(()=>authenticate(true)),
         child:const Text('Apply to Join Biteway  •  Flexible Hours & Weekly Payouts',textAlign:TextAlign.center,style:TextStyle(fontWeight:FontWeight.bold))
       )
     ])
   ),
   const SizedBox(height:18),Center(child:OutlinedButton.icon(onPressed:()=>setState(()=>notice='Contact delivery partner support through the Biteway help channel.'),icon:const Icon(Icons.mail_outline),label:const Text('Partner Email Support')))
 ])))))
 :ListView(padding:const EdgeInsets.all(18),children:[
   const PremiumHero(accent:Color(0xFFFFB52E),icon:Icons.delivery_dining_rounded,title:'Ride. Deliver. Earn.',subtitle:'Every delivery moves you forward.'),
   if(notice.isNotEmpty)Padding(padding:const EdgeInsets.all(10),child:Text(notice,style:const TextStyle(color:Color(0xFFFF9A70)))),
   if(profile==null)Card(color:const Color(0xFF202B3A),child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Apply as delivery partner',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),input('Full name',name),input('Phone number',phone),DropdownButtonFormField<String>(value:vehicle,items:const [DropdownMenuItem(value:'bike',child:Text('Bike')),DropdownMenuItem(value:'scooter',child:Text('Scooter')),DropdownMenuItem(value:'bicycle',child:Text('Bicycle')),DropdownMenuItem(value:'other',child:Text('Other'))],onChanged:(v)=>setState(()=>vehicle=v??'bike'),decoration:const InputDecoration(labelText:'Vehicle type')),input('Vehicle registration number',vehicleNo),const SizedBox(height:12),FilledButton(onPressed:busy?null:()=>run(apply),child:const Text('Submit for verification'))])))
   else ...[Card(color:const Color(0xFF202B3A),child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Partner verification',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),Text('Status: ${profile!['status']}',style:const TextStyle(color:Color(0xFFFF9A70))),Text('Vehicle: ${profile!['vehicleType']} · ${profile!['vehicleNumber']??''}'),SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Go online'),subtitle:const Text('Receive assigned delivery jobs after approval.'),value:profile!['isOnline']==true,onChanged:profile!['status']=='approved'&&!busy?(v)=>run(()=>online(v)):null)]))),const Text('Assigned deliveries',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),if(jobs.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No assigned deliveries yet.',style:TextStyle(color:Colors.white60))),for(final j in jobs)Card(color:const Color(0xFF202B3A),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Order #${j['orderNumber']}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18)),Text('Pickup: ${j['pickupAddress']}, ${j['pickupCity']}'),Text('Drop: ${j['dropAddress']}, ${j['dropCity']}'),Text('Status: ${j['status']}'),const SizedBox(height:8),Wrap(spacing:8,children:[if(j['status']=='assigned')FilledButton(onPressed:()=>run(()=>updateJob(j['id'],'accepted')),child:const Text('Accept')),if(j['status']=='accepted')FilledButton(onPressed:()=>run(()=>updateJob(j['id'],'picked_up')),child:const Text('Picked up')),if(j['status']=='picked_up')FilledButton(onPressed:()=>run(()=>updateJob(j['id'],'delivered')),child:const Text('Delivered'))])])))]
 ]));

}
