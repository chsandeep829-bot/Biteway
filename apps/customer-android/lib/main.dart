import 'package:flutter/material.dart';

void main() => runApp(const BitewayApp());

class BitewayApp extends StatelessWidget {
  const BitewayApp({super.key});

  static const orange = Color(0xFFFF6B35);
  static const background = Color(0xFF101010);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Biteway',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        colorScheme: ColorScheme.fromSeed(seedColor: orange, brightness: Brightness.dark),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(backgroundColor: background, surfaceTintColor: Colors.transparent),
      ),
      home: const CustomerHomePage(),
    );
  }
}

class CustomerHomePage extends StatelessWidget {
  const CustomerHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('BITEWAY', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, color: BitewayApp.orange)),
          Text('Your food. Your way.', style: TextStyle(fontSize: 11, color: Colors.white60)),
        ]),
        actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.location_on_outlined))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Hungry?', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Discover something delicious near you.', style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 22),
          TextField(
            decoration: InputDecoration(
              hintText: 'Search restaurants or dishes',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: const Color(0xFF202020),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 28),
          const Text('Explore', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: const Color(0xFF25201D), borderRadius: BorderRadius.circular(20), border: Border.all(color: BitewayApp.orange.withValues(alpha: .35))),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('GOOD FOOD. GOOD MOOD.', style: TextStyle(color: BitewayApp.orange, fontWeight: FontWeight.bold, letterSpacing: 1)),
              SizedBox(height: 8),
              Text('Your next favourite meal is waiting.', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              SizedBox(height: 6),
              Text('Restaurant discovery will appear here when the Biteway API is connected.', style: TextStyle(color: Colors.white60)),
            ]),
          ),
          const SizedBox(height: 28),
          const Text('Popular near you', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Restaurants will be shown based on your selected delivery location.', style: TextStyle(color: Colors.white60)),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF191919),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.favorite_border), label: 'Favourites'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }
}
