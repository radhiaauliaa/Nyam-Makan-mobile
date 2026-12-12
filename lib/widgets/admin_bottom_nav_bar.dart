import 'package:flutter/material.dart';

import 'custom_bottom_nav_bar.dart';

class AdminBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const AdminBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return CustomBottomNavBar(
      currentIndex: currentIndex,
      onTap: onTap,
      items: [
        BottomNavItem(icon: Icons.home, label: 'Home'),
        BottomNavItem(icon: Icons.people, label: 'Users'),
        BottomNavItem(icon: Icons.restaurant, label: 'Resto'),
        BottomNavItem(icon: Icons.workspace_premium, label: 'Premium'),
      ],
    );
  }
}
