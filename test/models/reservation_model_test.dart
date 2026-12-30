import 'package:flutter_test/flutter_test.dart';
import 'package:nyam_makaaan2/models/reservation_model.dart';

void main() {
  Reservation reservation(String status) {
    return Reservation(
      id: 'reservation-1',
      userId: 'user-1',
      restaurantId: 'restaurant-1',
      restaurantName: 'Test Resto',
      customerName: 'Test User',
      customerPhone: '08123456789',
      guestCount: 2,
      date: DateTime(2026, 12, 29),
      time: '19:00',
      area: 'Indoor',
      menuItems: const [],
      totalAmount: 100000,
      dpAmount: 50000,
      paymentMethod: 'transfer',
      status: status,
      createdAt: DateTime(2026, 12, 1),
    );
  }

  test('reservations in progress can be cancelled', () {
    for (final status in [
      'pending',
      'pending_review',
      'waiting_user_response',
      'awaiting_payment',
      'payment_review',
      'payment_rejected',
    ]) {
      expect(reservation(status).isCancellable, isTrue, reason: status);
    }
  });

  test('confirmed and finished reservations cannot be cancelled', () {
    for (final status in [
      'confirmed',
      'accepted',
      'rejected',
      'expired',
      'completed',
      'cancelled',
    ]) {
      expect(reservation(status).isCancellable, isFalse, reason: status);
    }
  });
}
