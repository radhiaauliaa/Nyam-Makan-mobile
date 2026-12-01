import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:firebase_analytics/firebase_analytics.dart';

class AnalyticsService {
  static final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;

  // Mengakses instance Analytics
  static FirebaseAnalytics get instance => _analytics;

  // Mencatat halaman yang dibuka
  static Future<void> logScreenView(String screenName) async {
    await _record(
      () => _analytics.logScreenView(
        screenName: screenName,
        screenClass: screenName,
      ),
    );
  }

  // Login
  static Future<void> logLogin(String method) async {
    await _record(() => _analytics.logLogin(loginMethod: method));
  }

  // Registrasi
  static Future<void> logRegister(String method) async {
    await _record(() => _analytics.logSignUp(signUpMethod: method));
  }

  // Pencarian
  static Future<void> logSearch(String keyword) async {
    await _record(() => _analytics.logSearch(searchTerm: keyword));
  }

  // Penggunaan chatbot
  static Future<void> logChatbotUsage() async {
    await _record(() => _analytics.logEvent(name: 'chatbot_usage'));
  }

  // Reservasi berhasil
  static Future<void> logReservation() async {
    await _record(() => _analytics.logEvent(name: 'reservation_created'));
  }

  // Menu disukai
  static Future<void> logLikeMenu({String? menuId}) async {
    await logActivity(
      'like_menu',
      parameters: menuId == null ? null : {'menu_id': menuId},
    );
  }

  static Future<void> logViewRestaurant(String restaurantId) async {
    await logActivity(
      'view_restaurant',
      parameters: {'restaurant_id': restaurantId},
    );
  }

  static Future<void> logViewMenu(String restaurantId) async {
    await logActivity('view_menu', parameters: {'restaurant_id': restaurantId});
  }

  // Restoran disukai
  static Future<void> logLikeRestaurant() async {
    await _record(() => _analytics.logEvent(name: 'like_restaurant'));
  }

  static Future<void> logPurchase({
    required double value,
    required String transactionId,
  }) async {
    await _record(
      () => _analytics.logPurchase(
        currency: 'IDR',
        value: value,
        transactionId: transactionId,
      ),
    );
  }

  static Future<void> logActivity(
    String name, {
    Map<String, Object>? parameters,
  }) async {
    await _record(
      () => _analytics.logEvent(name: name, parameters: parameters),
    );
  }

  static Future<void> _record(Future<void> Function() operation) async {
    try {
      await operation();
    } on PlatformException catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Firebase Analytics',
        ),
      );
    }
  }
}
