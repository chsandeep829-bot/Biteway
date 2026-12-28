import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:geolocator_android/geolocator_android.dart';
import 'package:url_launcher/url_launcher.dart';
import 'location_picker.dart';
import 'package:biteway_shared_widgets/shared_widgets.dart';

bool bitewayFirebaseReady = false;
String? bitewayFirebaseStartupError;
final FlutterLocalNotificationsPlugin deliveryNotifications = FlutterLocalNotificationsPlugin();
bool deliveryNotificationsReady = false;

Future<void> initializeDeliveryNotifications() async {
  const settings = InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'));
  await deliveryNotifications.initialize(settings);
  final android = deliveryNotifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(const AndroidNotificationChannel('biteway_delivery_offers_v2','New delivery offers',description:'Audible alerts when a new Biteway delivery is assigned.',importance:Importance.max,playSound:true,enableVibration:true));
  await android?.requestNotificationsPermission();
  deliveryNotificationsReady = true;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Paint the first Flutter frame immediately; Firebase must never block app launch.
  runApp(const BitewayDeliveryApp());
  unawaited(initializeDeliveryNotifications().catchError((Object _) {}));
  try {
    await Firebase.initializeApp();
    bitewayFirebaseReady = true;
  } catch (error) {
    bitewayFirebaseStartupError = error.toString();
  }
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
 int selectedTab=0;
 static const api='https://delivery.s-d.us.ci/api/v1',key='AIzaSyBX1koLbeFhVFzaQZNH4wKh56Pj1bDh9tg',storage=FlutterSecureStorage();
 String? token,email,refreshToken;bool verified=false;String notice='';bool busy=false,showPassword=false,rememberLogin=true;Map? profile;List jobs=[];
 StreamSubscription<Position>? locationSubscription;Timer? jobsTimer;Timer? locationHeartbeatTimer;bool sendingLocation=false;bool jobsLoadedOnce=false;final Set<String> knownJobIds={};
 final emailC=TextEditingController(),passwordC=TextEditingController(),name=TextEditingController(),phone=TextEditingController(),vehicleNo=TextEditingController();
 String vehicle='bike';
 Future<void> _saveSession(String? idToken,String? newRefreshToken) async {
  token=idToken;
  refreshToken=newRefreshToken??refreshToken;
  if(rememberLogin&&token!=null&&refreshToken!=null){
   await storage.write(key:'biteway_delivery_token',value:token!);
   await storage.write(key:'biteway_delivery_refresh_token',value:refreshToken!);
   await storage.write(key:'biteway_delivery_remember_login',value:'true');
  }else{
   await storage.delete(key:'biteway_delivery_token');
   await storage.delete(key:'biteway_delivery_refresh_token');
   await storage.write(key:'biteway_delivery_remember_login',value:'false');
  }
 }
 Future<void> _refreshFirebaseSessionToken() async {
  if(refreshToken==null||refreshToken!.isEmpty)throw Exception('Please sign in again to continue.');
  final response=await http.post(
   Uri.https('securetoken.googleapis.com','/v1/token',{'key':key.trim()}),
   headers:{'Content-Type':'application/x-www-form-urlencoded'},
   body:Uri(queryParameters:{'grant_type':'refresh_token','refresh_token':refreshToken}).query,
  ).timeout(const Duration(seconds:25));
  final data=jsonDecode(response.body) as Map<String,dynamic>;
  if(response.statusCode!=200)throw Exception('Your saved login expired. Please sign in again.');
  await _saveSession(data['id_token']?.toString(),data['refresh_token']?.toString());
 }
 Future<Map<String,dynamic>> request(String path,{String method='GET',Map<String,dynamic>? body,bool auth=true})async{
  final u=Uri.parse('$api$path');
  Future<http.Response> send() {
   final h=<String,String>{'Content-Type':'application/json'};
   if(auth&&token!=null)h['Authorization']='Bearer $token';
   return method=='GET'?http.get(u,headers:h):http.post(u,headers:h,body:jsonEncode(body??{}));
  }
  var response=await send().timeout(const Duration(seconds:25));
  if(auth&&response.statusCode==401&&refreshToken!=null){
   await _refreshFirebaseSessionToken();
   response=await send().timeout(const Duration(seconds:25));
  }
  final d=jsonDecode(response.body) as Map<String,dynamic>;
  if(response.statusCode<200||response.statusCode>=300)throw Exception(d['error']??'Request failed');
  return d;
 }
 @override void initState(){super.initState();restore();jobsTimer=Timer.periodic(const Duration(seconds:15),(_){if(token!=null&&profile?['status']=='approved')_refreshJobs();});}
 Future<void> restore() async {
  try {
   rememberLogin=await storage.read(key:'biteway_delivery_remember_login')!='false';
   final savedSeenJobs=await storage.read(key:'biteway_delivery_seen_job_ids');
   if(savedSeenJobs!=null&&savedSeenJobs.isNotEmpty)knownJobIds.addAll(savedSeenJobs.split('|').where((id)=>id.isNotEmpty));
   if(!rememberLogin){await storage.delete(key:'biteway_delivery_token');await storage.delete(key:'biteway_delivery_refresh_token');}
   if(rememberLogin){
    token=await storage.read(key:'biteway_delivery_token');
    refreshToken=await storage.read(key:'biteway_delivery_refresh_token');
    if(token!=null){
     try{
      if(refreshToken!=null)await _refreshFirebaseSessionToken();
      await refresh();
     }catch(_){
      token=null;refreshToken=null;verified=false;
      await storage.delete(key:'biteway_delivery_token');
      await storage.delete(key:'biteway_delivery_refresh_token');
      notice='Your saved login expired. Please sign in again.';
     }
    }
   }
  }catch(error){if(mounted)notice='Startup recovery: $error';}
  if(mounted)setState((){});
 }
 Future<void> authenticate(bool register)async{
  final endpoint=register?'accounts:signUp':'accounts:signInWithPassword';
  final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/$endpoint',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'email':emailC.text.trim(),'password':passwordC.text,'returnSecureToken':true})).timeout(const Duration(seconds:25));
  final d=jsonDecode(r.body) as Map<String,dynamic>;if(r.statusCode!=200)throw Exception(d['error']?['message']??'Sign in failed');
  email=emailC.text.trim();await _saveSession(d['idToken']?.toString(),d['refreshToken']?.toString());
  if(register){verified=false;await request('/auth/email/verification',method:'POST');setState(()=>notice='Account created. Verify your email using the link sent by Biteway, then sign in.');}
  else{await refresh();}
 }
 Future<void> resetPassword()async{if(emailC.text.trim().isEmpty)throw Exception('Enter your email address first.');final r=await http.post(Uri.https('identitytoolkit.googleapis.com','/v1/accounts:sendOobCode',{'key':key.trim()}),headers:{'Content-Type':'application/json'},body:jsonEncode({'requestType':'PASSWORD_RESET','email':emailC.text.trim()})).timeout(const Duration(seconds:25));if(r.statusCode!=200){final d=jsonDecode(r.body);throw Exception(d['error']?['message']??'Could not send reset link');}notice='If this email is registered, a password reset link has been sent.';}
 Future<void> signInWithGoogle() async {
  if (!bitewayFirebaseReady) throw Exception('Google sign-in is still starting. Please try again in a moment.');
  final account = await GoogleSignIn(serverClientId: '984887748005-d64mafh9lldem67sec8120660dj3el5u.apps.googleusercontent.com').signIn(); if (account == null) return;
  final googleAuth = await account.authentication;
  final credential = GoogleAuthProvider.credential(idToken: googleAuth.idToken);
  final result = await FirebaseAuth.instance.signInWithCredential(credential);
  final googleToken = await result.user?.getIdToken();
  if (googleToken == null) throw Exception('Google sign-in did not return a Firebase ID token.');
  email = result.user?.email;
  await _saveSession(googleToken,result.user?.refreshToken);
  await refresh();
 }
 Future<void> refresh()async{await request('/auth/me');verified=true;final p=await request('/ops/delivery/me');profile=p['profile'];await _loadJobs(playAlert:true);if(profile?['isOnline']==true){await _startLocationUpdates();}else{await locationSubscription?.cancel();locationSubscription=null;}if(mounted)setState((){});}
 Future<void> _loadJobs({bool playAlert=true})async{
  final response=await request('/ops/delivery/jobs');
  final items=List<Map<String,dynamic>>.from((response['items']??[]).map((x)=>Map<String,dynamic>.from(x as Map)));
  final currentAssigned=items.where((x)=>x['status']=='assigned').map((x)=>'${x['id']}').toSet();
  final newOffers=currentAssigned.difference(knownJobIds);
  jobs=items;
  knownJobIds..clear()..addAll(items.map((x)=>'${x['id']}'));
  await storage.write(key:'biteway_delivery_seen_job_ids',value:knownJobIds.join('|'));
  if(playAlert&&newOffers.isNotEmpty){
   unawaited(_playNewDeliveryOfferAlert(newOffers.length));
   if(mounted)setState(()=>notice=''+newOffers.length.toString()+' new delivery offer'+(newOffers.length==1?'':'s')+' received. Accept or reject it.');
  }
  jobsLoadedOnce=true;
  if(mounted)setState((){});
 }
 Future<void> _playNewDeliveryOfferAlert(int count) async {
  if(deliveryNotificationsReady){
   try{
    await deliveryNotifications.show(7201,'New Biteway delivery offer',
     '$count new order${count==1?'':'s'} assigned. Open Biteway to accept or reject.',
     const NotificationDetails(android:AndroidNotificationDetails('biteway_delivery_offers_v2','New delivery offers',channelDescription:'Audible alerts when a new Biteway delivery is assigned.',importance:Importance.max,priority:Priority.max,playSound:true,enableVibration:true,ticker:'New delivery offer')));
   }catch(_){}
  }
  for(var i=0;i<3;i++){try{await SystemSound.play(SystemSoundType.alert);}catch(_){} if(i<2)await Future<void>.delayed(const Duration(milliseconds:420));}
  try{await HapticFeedback.vibrate();}catch(_){}
 }
 int _samePickupCount(Map job){
  final restaurantId=job['restaurantId'];
  return jobs.where((x)=>x['restaurantId']==restaurantId&&restaurantId!=null&&x['status']!='delivered'&&x['status']!='cancelled'&&x['status']!='rejected').length;
 }
 Future<void> run(Future<void> Function() fn)async{setState(()=>busy=true);try{await fn();setState(()=>notice='Updated successfully.');}catch(e){setState(()=>notice=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
 Future<void> apply()async{await request('/ops/delivery/apply',method:'POST',body:{'fullName':name.text.trim(),'phone':phone.text.trim(),'vehicleType':vehicle,'vehicleNumber':vehicleNo.text.trim()});await refresh();}
 Future<void> _refreshJobs()async{try{await _loadJobs();}catch(_){}}
 Future<void> _startLocationUpdates()async{await locationSubscription?.cancel();locationHeartbeatTimer?.cancel();final settings=AndroidSettings(accuracy:LocationAccuracy.high,distanceFilter:15,intervalDuration:const Duration(seconds:15),foregroundNotificationConfig:const ForegroundNotificationConfig(notificationTitle:'Biteway Delivery is online',notificationText:'Sharing live location for active deliveries.',notificationChannelName:'Biteway live delivery tracking',enableWakeLock:true,setOngoing:true));locationSubscription=Geolocator.getPositionStream(locationSettings:settings).listen((position){_sendPosition(position);},onError:(Object error){if(mounted)setState(()=>notice='Live GPS paused: $error');});try{final current=await Geolocator.getCurrentPosition(locationSettings:const LocationSettings(accuracy:LocationAccuracy.high,timeLimit:Duration(seconds:15)));await _sendPosition(current);}catch(_){}locationHeartbeatTimer=Timer.periodic(const Duration(seconds:30),(_){if(token==null||profile?['isOnline']!=true)return;Geolocator.getCurrentPosition(locationSettings:const LocationSettings(accuracy:LocationAccuracy.high,timeLimit:Duration(seconds:15))).then(_sendPosition).catchError((Object _){});});}
 Future<void> _sendPosition(Position position)async{if(sendingLocation||token==null||profile?['isOnline']!=true)return;sendingLocation=true;try{await request('/ops/delivery/location',method:'POST',body:{'latitude':position.latitude,'longitude':position.longitude});}catch(_){}finally{sendingLocation=false;}}
 Future<void> online(bool value)async{if(value){if(!await Geolocator.isLocationServiceEnabled())throw Exception('Turn on device location before going online.');var permission=await Geolocator.checkPermission();if(permission==LocationPermission.denied)permission=await Geolocator.requestPermission();if(permission==LocationPermission.denied||permission==LocationPermission.deniedForever)throw Exception('Allow location permission before going online so customers can track their delivery.');}await request('/ops/delivery/online',method:'POST',body:{'online':value});if(!value){await locationSubscription?.cancel();locationSubscription=null;locationHeartbeatTimer?.cancel();locationHeartbeatTimer=null;}await refresh();}
 Future<void> openNavigation(Map job)async{final isDrop=job['status']=='picked_up';final lat=isDrop?job['dropLatitude']:job['pickupLatitude'];final lon=isDrop?job['dropLongitude']:job['pickupLongitude'];if(lat==null||lon==null)throw Exception('This delivery has no saved map pin yet.');final url=Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lon&travelmode=driving');if(!await launchUrl(url,mode:LaunchMode.externalApplication))throw Exception('Could not open navigation.');}
Widget _buildTabPage(int index) {
 switch(index) {
 case 1: return ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Your deliveries',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
  for(final j in jobs.where((x)=>x['status']!='delivered'&&x['status']!='cancelled'))
   Card(color:const Color(0xFF202B3A),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('Order #${j['orderNumber']} · ${j['status']}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17)),
    if(_samePickupCount(j)>1)Text('Same pickup batch · ${_samePickupCount(j)} active orders',style:const TextStyle(color:Color(0xFFFFB52E),fontWeight:FontWeight.w600)),
    if(j['status']=='assigned')const Text('New delivery offer · Accept or reject',style:TextStyle(color:Color(0xFFFFB52E))),
    Text('Pickup: ${j['pickupAddress']}, ${j['pickupCity']}'),
    Text('Drop: ${j['dropAddress']}, ${j['dropCity']}'),
    if(j['pickupLatitude']!=null&&j['pickupLongitude']!=null&&j['dropLatitude']!=null&&j['dropLongitude']!=null)
     BitewayTrackingMap(height:190,points:[BitewayMapPoint(latitude:double.parse('${j['pickupLatitude']}'),longitude:double.parse('${j['pickupLongitude']}'),color:'#11A6A0',label:'Pickup'),BitewayMapPoint(latitude:double.parse('${j['dropLatitude']}'),longitude:double.parse('${j['dropLongitude']}'),color:'#FFB52E',label:'Dropoff')]),
    Wrap(spacing:8,children:[
     OutlinedButton.icon(onPressed:()=>run(()=>openNavigation(j)),icon:const Icon(Icons.navigation),label:const Text('Navigate')),
     if(j['status']=='assigned')FilledButton(onPressed:busy?null:()=>run(()=>updateJob(j['id'],'accepted')),child:const Text('Accept')),
     if(j['status']=='assigned')OutlinedButton(onPressed:busy?null:()=>run(()=>updateJob(j['id'],'rejected')),child:const Text('Reject')),
     if(j['status']=='accepted')FilledButton(onPressed:busy?null:()=>run(()=>updateJob(j['id'],'picked_up')),child:const Text('Picked up')),
     if(j['status']=='picked_up')FilledButton(onPressed:()=>run(()=>updateJob(j['id'],'delivered')),child:const Text('Delivered')),
    ]),
   ]))),
  if(jobs.where((x)=>x['status']!='delivered'&&x['status']!='cancelled').isEmpty)
   const Padding(padding:EdgeInsets.all(20),child:Text('No active deliveries assigned right now.')),
 ]);
 case 2: return ListView(padding:const EdgeInsets.all(18),children:[
  const PremiumHero(accent:Color(0xFFFFB52E),icon:Icons.account_balance_wallet_rounded,title:'Delivery earnings',subtitle:'Transparent partner payout summary.'),
  const Card(child:Padding(padding:EdgeInsets.all(20),child:Column(children:[Icon(Icons.payments_outlined,size:46),SizedBox(height:10),Text('Payout tracking is not enabled yet',style:TextStyle(fontWeight:FontWeight.bold,fontSize:17)),SizedBox(height:6),Text('Biteway currently tracks delivery status and COD orders. Base pay, distance pay, bonuses, tips and payout history will appear here after settlement rules are configured. No estimated earnings are displayed.',textAlign:TextAlign.center)]))),
 ]);
 case 3: return ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Delivery history',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
  for(final j in jobs.where((x)=>x['status']=='delivered'||x['status']=='cancelled'))
   Card(child:ListTile(leading:Icon(j['status']=='delivered'?Icons.check_circle:Icons.cancel_outlined),title:Text('Order #${j['orderNumber']}'),subtitle:Text('${j['status']} · ${j['dropCity']??''}'))),
  if(jobs.where((x)=>x['status']=='delivered'||x['status']=='cancelled').isEmpty)
   const Padding(padding:EdgeInsets.all(20),child:Text('Completed deliveries will appear here.')),
 ]);
 default: return ListView(padding:const EdgeInsets.all(18),children:[
  const Text('Delivery profile',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
  if(profile!=null) Card(child:ListTile(leading:const Icon(Icons.delivery_dining),title:Text(profile!['fullName']??'Delivery partner'),subtitle:Text('${profile!['vehicleType']} · ${profile!['vehicleNumber']??''} · ${profile!['status']}'))),
  if(profile!=null) SwitchListTile(
    contentPadding:EdgeInsets.zero,
    title:Text(profile!['isOnline']==true?'You are online':'You are offline'),
    subtitle:Text(profile!['status']=='approved'
      ?(profile!['isOnline']==true?'You can receive an automatic order assignment.':'Go online to receive nearby delivery orders.')
      :'Online availability unlocks after admin approval.'),
    value:profile!['isOnline']==true,
    onChanged:profile!['status']=='approved'&&!busy?(value)=>run(()=>online(value)):null,
  ),
 ]);
 }
}
 @override void dispose(){locationSubscription?.cancel();jobsTimer?.cancel();locationHeartbeatTimer?.cancel();super.dispose();}
 Future<void> updateJob(String id,String status)async{await request('/ops/delivery/jobs/$id/status',method:'POST',body:{'status':status});await refresh();}
 void loginDialog(){showDialog(context:context,builder:(ctx)=>AlertDialog(title:const Text('Delivery partner sign in'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:emailC,decoration:const InputDecoration(labelText:'Email')),TextField(controller:passwordC,obscureText:true,decoration:const InputDecoration(labelText:'Password'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),TextButton(onPressed:()async{try{await authenticate(true);if(ctx.mounted)Navigator.pop(ctx);}catch(e){setState(()=>notice=e.toString());}},child:const Text('Register')),FilledButton(onPressed:()async{try{await authenticate(false);if(ctx.mounted)Navigator.pop(ctx);}catch(e){setState(()=>notice=e.toString());}},child:const Text('Sign in'))]));}
 Widget input(String label,TextEditingController c,{bool secret=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:TextField(controller:c,keyboardType:label.toLowerCase().contains('email')?TextInputType.emailAddress:TextInputType.text,autofillHints:secret?const [AutofillHints.password]:const [AutofillHints.email],obscureText:secret&&!showPassword,decoration:InputDecoration(labelText:label,prefixIcon:Icon(secret?Icons.lock_outline:Icons.email_outlined),border:const OutlineInputBorder(),suffixIcon:secret?IconButton(onPressed:()=>setState(()=>showPassword=!showPassword),icon:Icon(showPassword?Icons.visibility_off:Icons.visibility)):null)));
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('BITEWAY DELIVERY',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:1.5)),actions:[if(token==null)IconButton(onPressed:loginDialog,icon:const Icon(Icons.person_outline))else IconButton(onPressed:()async{
 try{
  if(profile?['isOnline']==true)await request('/ops/delivery/online',method:'POST',body:{'online':false});
  await locationSubscription?.cancel();locationSubscription=null;locationHeartbeatTimer?.cancel();locationHeartbeatTimer=null;
  try{await FirebaseAuth.instance.signOut();}catch(_){}
  try{await GoogleSignIn().signOut();}catch(_){}
  token=null;refreshToken=null;verified=false;profile=null;jobs=[];
  await storage.delete(key:'biteway_delivery_token');await storage.delete(key:'biteway_delivery_refresh_token');
  if(mounted)setState(()=>notice='Signed out successfully.');
 }catch(error){if(mounted)setState(()=>notice=error.toString());}
},icon:const Icon(Icons.logout))]),
 body:IndexedStack(index:(token != null && verified)?selectedTab:0,children:[ListView(padding:const EdgeInsets.all(18),children:[
 const PremiumHero(accent:Color(0xFFFFB52E),icon:Icons.delivery_dining_rounded,title:'Ride. Deliver. Earn.',subtitle:'Every delivery moves you forward.'),const Text('Ready when you are.',style:TextStyle(fontSize:30,fontWeight:FontWeight.bold)),const Text('Your delivery partner workspace.',style:TextStyle(color:Colors.white60)),
 if(notice.isNotEmpty)Padding(padding:const EdgeInsets.all(10),child:Text(notice,style:const TextStyle(color:Color(0xFFFF9A70)))),
 if(token==null||!verified)Card(color:const Color(0xFF202B3A),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24)),child:Padding(padding:const EdgeInsets.all(22),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Icon(Icons.delivery_dining_rounded,size:72,color:Color(0xFFFFB52E)),const SizedBox(height:14),const Text('Welcome to Biteway Delivery',textAlign:TextAlign.center,style:TextStyle(fontSize:25,fontWeight:FontWeight.bold)),const SizedBox(height:8),const Text('Sign in or create an account to join the Biteway delivery network.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white60)),const SizedBox(height:18),input('Email address',emailC),input('Password',passwordC,secret:true),CheckboxListTile(contentPadding:EdgeInsets.zero,value:rememberLogin,onChanged:busy?null:(value)async{rememberLogin=value??true;await storage.write(key:'biteway_delivery_remember_login',value:rememberLogin?'true':'false');if(!rememberLogin){await storage.delete(key:'biteway_delivery_token');await storage.delete(key:'biteway_delivery_refresh_token');}if(mounted)setState((){});},title:const Text('Keep me signed in on this device'),controlAffinity:ListTileControlAffinity.leading),Align(alignment:Alignment.centerRight,child:TextButton(onPressed:busy?null:()=>run(resetPassword),child:const Text('Forgot password?'))),FilledButton(onPressed:busy?null:()=>run(()=>authenticate(false)),child:const Text('Sign in')),OutlinedButton.icon(onPressed:busy?null:()=>run(signInWithGoogle),icon:const Icon(Icons.g_mobiledata),label:const Text('Continue with Google')),TextButton(onPressed:busy?null:()=>run(()=>authenticate(true)),child:const Text('Create account'))])))
 else if(profile==null)Card(color:const Color(0xFF202B3A),child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 const Text('Apply as delivery partner',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),input('Full name',name),input('Phone number',phone),
 DropdownButtonFormField<String>(value:vehicle,items:const [DropdownMenuItem(value:'bike',child:Text('Bike')),DropdownMenuItem(value:'scooter',child:Text('Scooter')),DropdownMenuItem(value:'bicycle',child:Text('Bicycle')),DropdownMenuItem(value:'other',child:Text('Other'))],onChanged:(v)=>setState(()=>vehicle=v??'bike'),decoration:const InputDecoration(labelText:'Vehicle type')),
 input('Vehicle registration number',vehicleNo),const SizedBox(height:12),FilledButton(onPressed:busy?null:()=>run(apply),child:const Text('Submit for verification'))
 ])))
 else ...[
 Card(color:const Color(0xFF202B3A),child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 const Text('Partner verification',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),Text('Status: ${profile!['status']}',style:const TextStyle(color:Color(0xFFFF9A70))),Text('Vehicle: ${profile!['vehicleType']} · ${profile!['vehicleNumber']??''}'),
 SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Go online'),subtitle:const Text('Share live GPS while online and receive delivery jobs.'),value:profile!['isOnline']==true,onChanged:profile!['status']=='approved'&&!busy?(v)=>run(()=>online(v)):null)
 ]))),
 const Text('Assigned deliveries',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
 if(jobs.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No assigned deliveries yet.',style:TextStyle(color:Colors.white60))),
 for(final j in jobs)Card(color:const Color(0xFF202B3A),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Text('Order #${j['orderNumber']} · ${j['status']}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18)),
 if(_samePickupCount(j)>1)Text('Same pickup batch · ${_samePickupCount(j)} active orders',style:const TextStyle(color:Color(0xFFFFB52E),fontWeight:FontWeight.w600)),
 if(j['status']=='assigned')const Text('NEW OFFER · Please accept or reject',style:TextStyle(color:Color(0xFFFFB52E),fontWeight:FontWeight.bold)),
 Text('Pickup: ${j['pickupAddress']}, ${j['pickupCity']}'),Text('Drop: ${j['dropAddress']}, ${j['dropCity']}'),
 if(j['pickupLatitude']!=null&&j['pickupLongitude']!=null&&j['dropLatitude']!=null&&j['dropLongitude']!=null)Padding(padding:const EdgeInsets.symmetric(vertical:10),child:BitewayTrackingMap(height:190,points:[BitewayMapPoint(latitude:double.parse('${j['pickupLatitude']}'),longitude:double.parse('${j['pickupLongitude']}'),color:'#11A6A0',label:'Pickup'),BitewayMapPoint(latitude:double.parse('${j['dropLatitude']}'),longitude:double.parse('${j['dropLongitude']}'),color:'#FFB52E',label:'Dropoff'),if(j['deliveryLatitude']!=null&&j['deliveryLongitude']!=null)BitewayMapPoint(latitude:double.parse('${j['deliveryLatitude']}'),longitude:double.parse('${j['deliveryLongitude']}'),color:'#FF5B45',label:'Your live location')])),
 OutlinedButton.icon(onPressed:()=>run(()=>openNavigation(j)),icon:const Icon(Icons.navigation),label:Text(j['status']=='picked_up'?'Navigate to customer':'Navigate to restaurant')),
 const SizedBox(height:8),Wrap(spacing:8,children:[
 if(j['status']=='assigned')FilledButton(onPressed:busy?null:()=>run(()=>updateJob(j['id'],'accepted')),child:const Text('Accept')),
 if(j['status']=='assigned')OutlinedButton(onPressed:busy?null:()=>run(()=>updateJob(j['id'],'rejected')),child:const Text('Reject')),
 if(j['status']=='accepted')FilledButton(onPressed:busy?null:()=>run(()=>updateJob(j['id'],'picked_up')),child:const Text('Picked up')),
 if(j['status']=='picked_up')FilledButton(onPressed:()=>run(()=>updateJob(j['id'],'delivered')),child:const Text('Delivered')),
 ])
 ])))
 ],
 ]),_buildTabPage(1),_buildTabPage(2),_buildTabPage(3),_buildTabPage(4)]),
 bottomNavigationBar:(token != null && verified)?BitewayBottomNavigation(selectedIndex:selectedTab,onDestinationSelected:(i)=>setState(()=>selectedTab=i),items:const [BitewayNavigationItem(icon:Icons.home,label:'Home'),BitewayNavigationItem(icon:Icons.local_shipping,label:'Deliveries'),BitewayNavigationItem(icon:Icons.account_balance_wallet,label:'Earnings'),BitewayNavigationItem(icon:Icons.history,label:'History'),BitewayNavigationItem(icon:Icons.person,label:'Profile')]) : null);
}
