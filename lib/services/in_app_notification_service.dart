import 'package:cloud_firestore/cloud_firestore.dart';

class InAppNotificationService {
// ========== SEND NOTIFICATION FUNCTIONS ==========

  // 1. Reservasi Disetujui (Awaiting Payment)
  static Future<void> sendReservationApprovedNotification({
    required String userId,
    required String restaurantName,
    required String reservationDate,
    required String reservationTime,
    required String dpAmount,
  }) async {
    await _sendNotificationToUser(
      userId: userId,
      title: '✅ Reservasi Disetujui!',
      body:
          'Reservasi Anda di $restaurantName pada $reservationDate $reservationTime telah disetujui. Silakan bayar DP $dpAmount.',
      type: 'reservation_approved',
    );
  }

  // 2. Reservasi Ditolak
  static Future<void> sendReservationRejectedNotification({
    required String userId,
    required String restaurantName,
    required String rejectionReason,
  }) async {
    await _sendNotificationToUser(
      userId: userId,
      title: '❌ Reservasi Ditolak',
      body:
          'Mohon maaf, reservasi Anda di $restaurantName ditolak. Alasan: $rejectionReason',
      type: 'reservation_rejected',
    );
  }

  // 3. Reservasi Dikonfirmasi (Setelah Bayar DP)
  static Future<void> sendReservationConfirmedNotification({
    required String userId,
    required String restaurantName,
    required String reservationDate,
    required String reservationTime,
    required String tableNumber,
    required String area,
  }) async {
    await _sendNotificationToUser(
      userId: userId,
      title: '🎉 Reservasi Terkonfirmasi!',
      body:
          'Reservasi Anda di $restaurantName pada $reservationDate $reservationTime telah dikonfirmasi. Nomor Meja: $tableNumber ($area)',
      type: 'reservation_confirmed',
    );
  }

  // 4. Akun Ditangguhkan
  static Future<void> sendAccountSuspendedNotification({
    required String userId,
    required String suspensionReason,
    required String deletionDate,
  }) async {
    await _sendNotificationToUser(
      userId: userId,
      title: '⚠️ Akun Ditangguhkan',
      body:
          'Akun Anda telah ditangguhkan. Alasan: $suspensionReason. Akun akan dihapus pada $deletionDate jika tidak ada tindakan.',
      type: 'account_suspended',
    );
  }

  // 5. Restoran Ditangguhkan
  static Future<void> sendRestaurantSuspendedNotification({
    required String ownerId,
    required String restaurantName,
    required String suspensionReason,
    required String deletionDate,
    required String adminEmail,
  }) async {
    await _sendNotificationToUser(
      userId: ownerId,
      title: '⚠️ Restoran Ditangguhkan',
      body:
          'Restoran $restaurantName telah ditangguhkan. Alasan: $suspensionReason. Hubungi admin ($adminEmail) sebelum $deletionDate.',
      type: 'restaurant_suspended',
    );
  }

  // Helper: Send notification to specific user
  static Future<void> _sendNotificationToUser({
    required String userId,
    required String title,
    required String body,
    required String type,
  }) async {
    await FirebaseFirestore.instance.collection('notifications').add({
      'recipientId': userId,
      'recipientType': 'user',
      'userId': userId,
      'title': title,
      'body': body,
      'message': body,
      'type': type,
      'isRead': false,
      'createdAt': Timestamp.now(),
    });
  }

  // Get unread notifications count (support both userId and recipientId)
  static Stream<int> getUnreadNotificationsCount(String userId) {
    return FirebaseFirestore.instance
        .collection('notifications')
        .where('recipientId', isEqualTo: userId)
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((snapshot) => snapshot.docs.length);
  }

  // Get all notifications for user (support both userId and recipientId)
  static Stream<QuerySnapshot> getNotifications(String userId) {
    return FirebaseFirestore.instance
        .collection('notifications')
        .where('recipientId', isEqualTo: userId)
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots();
  }

  // Mark notification as read
  static Future<void> markAsRead(String notificationId) async {
    try {
      await FirebaseFirestore.instance
          .collection('notifications')
          .doc(notificationId)
          .update({'isRead': true, 'readAt': Timestamp.now()});
    } catch (e) {
      print('❌ Error marking notification as read: $e');
    }
  }

  // Mark all notifications as read
  static Future<void> markAllAsRead(String userId) async {
    try {
      final batch = FirebaseFirestore.instance.batch();
      final notifications = await FirebaseFirestore.instance
          .collection('notifications')
          .where('recipientId', isEqualTo: userId)
          .where('isRead', isEqualTo: false)
          .get();

      for (var doc in notifications.docs) {
        batch.update(doc.reference, {
          'isRead': true,
          'readAt': Timestamp.now(),
        });
      }

      await batch.commit();
      print('✅ All notifications marked as read');
    } catch (e) {
      print('❌ Error marking all as read: $e');
    }
  }
}
