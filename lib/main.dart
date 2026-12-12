// main.dart
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'utils/theme.dart';
import 'providers/auth_provider.dart';
import 'providers/restaurant_provider.dart';
import 'providers/reservation_provider.dart';
import 'providers/menu_provider.dart';
import 'screens/shared/auth_landing_screen.dart';
import 'screens/shared/internet_connection_gate.dart';
import 'providers/notification_provider.dart';
import 'providers/promo_provider.dart';
import 'providers/location_provider.dart';
import 'services/analytics_service.dart';
import 'firebase_options.dart';
import 'package:firebase_app_check/firebase_app_check.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // App Check Android tidak kompatibel dengan target web.
  // Untuk testing di Chrome, Firebase tetap dapat digunakan tanpa App Check.
  if (!kIsWeb) {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => RestaurantProvider()),
        ChangeNotifierProvider(create: (_) => ReservationProvider()),
        ChangeNotifierProvider(create: (_) => MenuProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => PromoProvider()),
        ChangeNotifierProvider(create: (_) => LocationProvider()),
      ],
      child: MaterialApp(
        title: 'Nyam! Makaan',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          primaryColor: AppColors.primaryOrange,
          colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primaryOrange),
          useMaterial3: true,
          dialogTheme: const DialogThemeData(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
          ),
          timePickerTheme: const TimePickerThemeData(
            backgroundColor: Colors.white,
            dialBackgroundColor: Color(0xFFF5F5F5),
          ),
        ),
        home: const AuthLandingScreen(),
        builder: (context, child) =>
            InternetConnectionGate(child: child ?? const SizedBox.shrink()),
        navigatorObservers: [
          FirebaseAnalyticsObserver(analytics: AnalyticsService.instance),
        ],
      ),
    );
  }
}
