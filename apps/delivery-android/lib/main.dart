import 'package:flutter/material.dart';

void main() => runApp(const BitewayDeliveryApp());

class BitewayDeliveryApp extends StatelessWidget {
  const BitewayDeliveryApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Biteway Delivery',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF101010),
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFF6B35), brightness: Brightness.dark),
      useMaterial3: true,
    ),
    home: const DeliveryHomePage(),
  );
}

class DeliveryHomePage extends StatelessWidget {
  const DeliveryHomePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('BITEWAY DELIVERY', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5))),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      const Text('Ready when you are.', style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('Your delivery partner workspace.', style: TextStyle(color: Colors.white60)),
      const SizedBox(height: 24),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: const Color(0xFF202020), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x55FF6B35))),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('GO ONLINE', style: TextStyle(color: Color(0xFFFF6B35), fontWeight: FontWeight.bold)),
          SizedBox(height: 8),
          Text('Delivery availability will appear here after partner verification and service-area launch.', style: TextStyle(color: Colors.white70)),
        ]),
      ),
      const SizedBox(height: 24),
      const ListTile(leading: Icon(Icons.assignment_outlined), title: Text('Assigned deliveries'), subtitle: Text('No live assignments connected yet')),
      const ListTile(leading: Icon(Icons.account_balance_wallet_outlined), title: Text('Earnings'), subtitle: Text('Payout reporting will be added')),
      const ListTile(leading: Icon(Icons.support_agent_outlined), title: Text('Help and safety'), subtitle: Text('Partner support tools planned')),
    ]),
  );
}
