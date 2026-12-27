import 'package:flutter/material.dart';

class BitewayNavigationItem {
  final IconData icon;
  final String label;

  const BitewayNavigationItem({required this.icon, required this.label});
}

class BitewayBottomNavigation extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<BitewayNavigationItem> items;

  const BitewayBottomNavigation({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.items,
  }) : assert(items.length >= 2);

  @override
  Widget build(BuildContext context) {
    final safeIndex = selectedIndex.clamp(0, items.length - 1).toInt();
    return NavigationBar(
      selectedIndex: safeIndex,
      onDestinationSelected: onDestinationSelected,
      destinations: [
        for (final item in items)
          NavigationDestination(
            icon: Icon(item.icon),
            label: item.label,
          ),
      ],
    );
  }
}
