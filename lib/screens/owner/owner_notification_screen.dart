import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../shared/notifications_screen.dart';

class OwnerNotificationScreen extends StatelessWidget {
  const OwnerNotificationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = context.watch<AuthProvider>().user?.id;
    if (userId == null) {
      return const Scaffold(
        body: Center(child: Text('Silakan masuk untuk melihat notifikasi.')),
      );
    }

    return NotificationsScreen(userId: userId);
  }
}
