import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'notification_service.dart';

class PremiumService {
  static const Map<int, int> packagePrices = {
    1: 15000,
    3: 42000,
    6: 78000,
    12: 144000,
  };

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final NotificationService _notificationService = NotificationService();

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('premium_requests');

  DocumentReference<Map<String, dynamic>> get _premiumConfig =>
      _firestore.collection('app_config').doc('premium');

  Future<Map<String, dynamic>> getOwnerPremiumData(String restaurantId) async {
    final restaurant = await _getOwnedVerifiedRestaurant(restaurantId);
    final configSnapshot = await _premiumConfig.get();
    final requestsSnapshot = await _requests
        .where('restaurantId', isEqualTo: restaurantId)
        .get();
    final requests = requestsSnapshot.docs.map(_serializeRequest).toList()
      ..sort(
        (left, right) =>
            (right['createdAt'] as int? ?? 0) -
            (left['createdAt'] as int? ?? 0),
      );
    final latestRequest = requests.isEmpty ? null : requests.first;
    final boostUntil = restaurant['boostUntil'];

    return {
      'restaurantId': restaurantId,
      'trialUsed':
          restaurant['premiumTrialUsed'] == true ||
          restaurant['premiumEverActivated'] == true,
      'boostUntil': boostUntil is Timestamp
          ? boostUntil.millisecondsSinceEpoch
          : null,
      'qrisImageUrl': _readOptionalSetting(
        configSnapshot.data(),
        'qrisImageUrl',
      ),
      'bankName': _readOptionalSetting(configSnapshot.data(), 'bankName'),
      'bankAccountNumber': _readOptionalSetting(
        configSnapshot.data(),
        'bankAccountNumber',
      ),
      'bankAccountHolder': _readOptionalSetting(
        configSnapshot.data(),
        'bankAccountHolder',
      ),
      'eWalletName': _readOptionalSetting(configSnapshot.data(), 'eWalletName'),
      'eWalletNumber': _readOptionalSetting(
        configSnapshot.data(),
        'eWalletNumber',
      ),
      'eWalletAccountHolder': _readOptionalSetting(
        configSnapshot.data(),
        'eWalletAccountHolder',
      ),
      'latestRequest': latestRequest == null
          ? null
          : {
              'id': latestRequest['id'],
              'status': latestRequest['status'],
              'durationMonths': latestRequest['durationMonths'],
              'amount': latestRequest['amount'],
              'createdAt': latestRequest['createdAt'],
              'reviewedAt': latestRequest['reviewedAt'],
              'rejectionReason': latestRequest['rejectionReason'],
            },
    };
  }

  Future<Map<String, dynamic>> startTrial(String restaurantId) async {
    final restaurantRef = await _getOwnedVerifiedRestaurantRef(restaurantId);
    final now = DateTime.now();
    final trialEndsAt = now.add(const Duration(days: 7));

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(restaurantRef);
      final restaurant = snapshot.data();
      if (restaurant == null) {
        throw StateError('Restoran tidak ditemukan.');
      }
      if (restaurant['premiumTrialUsed'] == true ||
          restaurant['premiumEverActivated'] == true) {
        throw StateError('Free trial hanya bisa digunakan satu kali.');
      }

      final currentBoostUntil = restaurant['boostUntil'];
      if (currentBoostUntil is Timestamp &&
          currentBoostUntil.toDate().isAfter(now)) {
        throw StateError('Premium resto masih aktif.');
      }

      transaction.update(restaurantRef, {
        'premiumTrialUsed': true,
        'boostUntil': Timestamp.fromDate(trialEndsAt),
        'premiumUpdatedAt': FieldValue.serverTimestamp(),
      });
    });

    return {'boostUntil': trialEndsAt.millisecondsSinceEpoch};
  }

  Future<void> cancelPremium(String restaurantId) async {
    final restaurantRef = await _getOwnedVerifiedRestaurantRef(restaurantId);
    final now = DateTime.now();

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(restaurantRef);
      final restaurant = snapshot.data();
      if (restaurant == null ||
          restaurant['ownerId'] != _currentUserId ||
          restaurant['status'] != 'verified') {
        throw StateError('Resto tidak ditemukan atau bukan milik Anda.');
      }

      final boostUntil = restaurant['boostUntil'];
      if (boostUntil is! Timestamp || !boostUntil.toDate().isAfter(now)) {
        throw StateError('Premium resto sedang tidak aktif.');
      }

      transaction.update(restaurantRef, {
        'boostUntil': FieldValue.delete(),
        'premiumCancelledAt': FieldValue.serverTimestamp(),
        'premiumCancelledBy': _currentUserId,
        'premiumUpdatedAt': FieldValue.serverTimestamp(),
        'premiumUpdatedBy': _currentUserId,
      });
    });
  }

  Future<void> submitRequest({
    required String restaurantId,
    required int durationMonths,
    required String paymentProofUrl,
    required String paymentMethod,
  }) async {
    final restaurant = await _getOwnedVerifiedRestaurant(restaurantId);
    final currentBoostUntil = restaurant['boostUntil'];
    if (currentBoostUntil is Timestamp &&
        currentBoostUntil.toDate().isAfter(DateTime.now())) {
      throw StateError(
        'Premium masih aktif. Batalkan atau tunggu sampai masa aktif berakhir untuk memilih paket baru.',
      );
    }

    final amount = packagePrices[durationMonths];
    if (amount == null) {
      throw ArgumentError('Durasi paket tidak valid.');
    }
    if (!paymentProofUrl.startsWith('https://res.cloudinary.com/')) {
      throw ArgumentError('Bukti pembayaran tidak valid.');
    }

    final configSnapshot = await _premiumConfig.get();
    if (!_isPaymentMethodConfigured(configSnapshot.data(), paymentMethod)) {
      throw StateError(
        'Metode pembayaran yang dipilih belum tersedia atau belum lengkap.',
      );
    }

    final pendingRequest = await _requests
        .where('restaurantId', isEqualTo: restaurantId)
        .where('status', isEqualTo: 'pending_review')
        .limit(1)
        .get();
    if (pendingRequest.docs.isNotEmpty) {
      throw StateError('Masih ada pengajuan Premium yang menunggu verifikasi.');
    }

    final requestRef = await _requests.add({
      'restaurantId': restaurantId,
      'restaurantName': restaurant['name']?.toString() ?? '',
      'ownerId': _currentUserId,
      'durationMonths': durationMonths,
      'amount': amount,
      'paymentMethod': paymentMethod,
      'paymentProofUrl': paymentProofUrl,
      'status': 'pending_review',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await _notificationService.notifyAdminsNewPremiumRequest(
      requestId: requestRef.id,
      restaurantId: restaurantId,
      restaurantName: restaurant['name']?.toString() ?? '',
    );
  }

  Future<Map<String, dynamic>> getAdminData() async {
    await _requireAdmin();
    final requestsSnapshot = await _requests
        .where('status', whereIn: ['pending_review', 'rejected'])
        .get();
    final now = Timestamp.now();
    final boostsSnapshot = await _firestore
        .collection('restaurants')
        .where('boostUntil', isGreaterThan: now)
        .get();

    final requests = requestsSnapshot.docs.map(_serializeRequest).toList();
    final pendingRequests =
        requests
            .where((request) => request['status'] == 'pending_review')
            .toList()
          ..sort(
            (left, right) =>
                (right['createdAt'] as int? ?? 0) -
                (left['createdAt'] as int? ?? 0),
          );
    final rejectedRequests =
        requests.where((request) => request['status'] == 'rejected').toList()
          ..sort(
            (left, right) =>
                (right['reviewedAt'] as int? ??
                    right['createdAt'] as int? ??
                    0) -
                (left['reviewedAt'] as int? ?? left['createdAt'] as int? ?? 0),
          );
    final activeBoosts =
        boostsSnapshot.docs
            .map((doc) {
              final restaurant = doc.data();
              final boostUntil = restaurant['boostUntil'];
              return {
                'id': doc.id,
                'name': restaurant['name']?.toString() ?? '',
                'status': restaurant['status'],
                'boostUntil': boostUntil is Timestamp
                    ? boostUntil.millisecondsSinceEpoch
                    : null,
              };
            })
            .where(
              (restaurant) =>
                  restaurant['status'] == 'verified' &&
                  restaurant['boostUntil'] != null,
            )
            .toList()
          ..sort(
            (left, right) =>
                (left['boostUntil'] as int) - (right['boostUntil'] as int),
          );

    return {
      'pendingRequests': pendingRequests,
      'rejectedRequests': rejectedRequests,
      'activeBoosts': activeBoosts,
    };
  }

  Future<String?> getAdminQris() async {
    await _requireAdmin();
    final configSnapshot = await _premiumConfig.get();
    return _readOptionalSetting(configSnapshot.data(), 'qrisImageUrl');
  }

  Future<Map<String, String?>> getAdminPaymentSettings() async {
    await _requireAdmin();
    final configSnapshot = await _premiumConfig.get();
    final settings = configSnapshot.data();
    return {
      'qrisImageUrl': _readOptionalSetting(settings, 'qrisImageUrl'),
      'bankName': _readOptionalSetting(settings, 'bankName'),
      'bankAccountNumber': _readOptionalSetting(settings, 'bankAccountNumber'),
      'bankAccountHolder': _readOptionalSetting(settings, 'bankAccountHolder'),
      'eWalletName': _readOptionalSetting(settings, 'eWalletName'),
      'eWalletNumber': _readOptionalSetting(settings, 'eWalletNumber'),
      'eWalletAccountHolder': _readOptionalSetting(
        settings,
        'eWalletAccountHolder',
      ),
    };
  }

  Future<void> setBankTransferDetails({
    required String bankName,
    required String bankAccountNumber,
    required String bankAccountHolder,
  }) async {
    await _requireAdmin();
    final values = <String, String>{
      'bankName': bankName.trim(),
      'bankAccountNumber': bankAccountNumber.trim(),
      'bankAccountHolder': bankAccountHolder.trim(),
    };
    _validatePaymentDetails(
      'Transfer bank',
      values['bankName']!,
      values['bankAccountNumber']!,
      values['bankAccountHolder']!,
    );
    await _savePaymentDetails(values);
  }

  Future<void> setEWalletDetails({
    required String eWalletName,
    required String eWalletNumber,
    required String eWalletAccountHolder,
  }) async {
    await _requireAdmin();
    final values = <String, String>{
      'eWalletName': eWalletName.trim(),
      'eWalletNumber': eWalletNumber.trim(),
      'eWalletAccountHolder': eWalletAccountHolder.trim(),
    };
    _validatePaymentDetails(
      'E-wallet',
      values['eWalletName']!,
      values['eWalletNumber']!,
      values['eWalletAccountHolder']!,
    );
    await _savePaymentDetails(values);
  }

  Future<void> _savePaymentDetails(Map<String, String> values) async {
    await _premiumConfig.set({
      for (final entry in values.entries)
        entry.key: entry.value.isEmpty ? FieldValue.delete() : entry.value,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': _currentUserId,
    }, SetOptions(merge: true));
  }

  Future<void> setQris(String qrisImageUrl) async {
    await _requireAdmin();
    if (!qrisImageUrl.startsWith('https://res.cloudinary.com/')) {
      throw ArgumentError('URL QRIS tidak valid.');
    }
    await _premiumConfig.set({
      'qrisImageUrl': qrisImageUrl,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': _currentUserId,
    }, SetOptions(merge: true));
  }

  bool _isPaymentMethodConfigured(
    Map<String, dynamic>? settings,
    String paymentMethod,
  ) {
    return switch (paymentMethod) {
      'qris' => _readOptionalSetting(settings, 'qrisImageUrl') != null,
      'bank_transfer' => _hasCompletePaymentDetails(settings, [
        'bankName',
        'bankAccountNumber',
        'bankAccountHolder',
      ]),
      'e_wallet' => _hasCompletePaymentDetails(settings, [
        'eWalletName',
        'eWalletNumber',
        'eWalletAccountHolder',
      ]),
      _ => false,
    };
  }

  bool _hasCompletePaymentDetails(
    Map<String, dynamic>? settings,
    List<String> keys,
  ) {
    return keys.every((key) => _readOptionalSetting(settings, key) != null);
  }

  String? _readOptionalSetting(Map<String, dynamic>? settings, String key) {
    final value = settings?[key];
    if (value is! String || value.trim().isEmpty) return null;
    return value.trim();
  }

  void _validatePaymentDetails(
    String method,
    String name,
    String number,
    String holder,
  ) {
    final values = [name, number, holder];
    final filledFields = values.where((value) => value.isNotEmpty).length;
    if (filledFields != 0 && filledFields != values.length) {
      throw ArgumentError(
        '$method harus diisi lengkap atau semua kolomnya dikosongkan.',
      );
    }
  }

  Future<void> reviewRequest({
    required String requestId,
    required String decision,
    String? rejectionReason,
  }) async {
    await _requireAdmin();
    if (!['approved', 'rejected'].contains(decision)) {
      throw ArgumentError('Keputusan tidak valid.');
    }
    final trimmedRejectionReason = rejectionReason?.trim();
    if (decision == 'rejected' &&
        (trimmedRejectionReason == null || trimmedRejectionReason.isEmpty)) {
      throw ArgumentError('Alasan penolakan wajib diisi.');
    }

    final requestRef = _requests.doc(requestId);
    final now = DateTime.now();
    final notificationData = await _firestore
        .runTransaction<Map<String, String>>((transaction) async {
          final requestSnapshot = await transaction.get(requestRef);
          final premiumRequest = requestSnapshot.data();
          if (premiumRequest == null ||
              premiumRequest['status'] != 'pending_review') {
            throw StateError(
              'Pengajuan ini sudah diproses atau tidak ditemukan.',
            );
          }

          final restaurantRef = _firestore
              .collection('restaurants')
              .doc(premiumRequest['restaurantId']?.toString() ?? '');
          final restaurantSnapshot = await transaction.get(restaurantRef);
          final restaurant = restaurantSnapshot.data();
          if (restaurant == null) {
            throw StateError('Resto tidak ditemukan.');
          }
          if (restaurant['status'] != 'verified') {
            throw StateError(
              'Boost hanya dapat diaktifkan untuk resto terverifikasi.',
            );
          }

          final update = <String, dynamic>{
            'status': decision,
            'reviewedAt': FieldValue.serverTimestamp(),
            'reviewedBy': _currentUserId,
          };
          if (decision == 'rejected') {
            update['rejectionReason'] = trimmedRejectionReason;
          }
          if (decision == 'approved') {
            final currentBoostUntil = restaurant['boostUntil'];
            final startDate =
                currentBoostUntil is Timestamp &&
                    currentBoostUntil.toDate().isAfter(now)
                ? currentBoostUntil.toDate()
                : now;
            final months = (premiumRequest['durationMonths'] as num?)?.toInt();
            if (months == null || !packagePrices.containsKey(months)) {
              throw StateError('Durasi paket pada pengajuan tidak valid.');
            }
            final boostUntil = Timestamp.fromDate(
              _addCalendarMonths(startDate, months),
            );

            transaction.update(restaurantRef, {
              'boostUntil': boostUntil,
              'premiumEverActivated': true,
              'premiumUpdatedAt': FieldValue.serverTimestamp(),
              'premiumUpdatedBy': _currentUserId,
            });
            update['boostUntil'] = boostUntil;
          }
          transaction.update(requestRef, update);
          return {
            'ownerId': premiumRequest['ownerId']?.toString() ?? '',
            'restaurantId': premiumRequest['restaurantId']?.toString() ?? '',
            'restaurantName':
                premiumRequest['restaurantName']?.toString() ?? '',
          };
        });

    final ownerId = notificationData['ownerId']!;
    if (ownerId.isNotEmpty) {
      await _notificationService.notifyPremiumRequestReviewed(
        ownerId: ownerId,
        requestId: requestId,
        restaurantId: notificationData['restaurantId']!,
        restaurantName: notificationData['restaurantName']!,
        approved: decision == 'approved',
        rejectionReason: trimmedRejectionReason,
      );
    }
  }

  Future<Map<String, dynamic>> _getOwnedVerifiedRestaurant(
    String restaurantId,
  ) async {
    final ref = await _getOwnedVerifiedRestaurantRef(restaurantId);
    final snapshot = await ref.get();
    return snapshot.data() ?? <String, dynamic>{};
  }

  Future<DocumentReference<Map<String, dynamic>>>
  _getOwnedVerifiedRestaurantRef(String restaurantId) async {
    final uid = _currentUserId;
    final restaurantRef = _firestore
        .collection('restaurants')
        .doc(restaurantId);
    final snapshots = await Future.wait([
      restaurantRef.get(),
      _firestore.collection('users').doc(uid).get(),
    ]);
    final restaurant = snapshots.first.data();
    final userData = snapshots.last.data();
    if (![
      'owner',
      'Pemilik Resto',
      'Pemilik Restoran',
    ].contains(userData?['role'])) {
      throw StateError('Akun ini tidak terdaftar sebagai pemilik resto.');
    }
    if (restaurant == null || restaurant['ownerId'] != uid) {
      throw StateError('Resto ini bukan milik akun Anda.');
    }
    if (restaurant['status'] != 'verified') {
      throw StateError('Resto harus terverifikasi untuk menggunakan Premium.');
    }
    return restaurantRef;
  }

  Future<void> _requireAdmin() async {
    final userId = _currentUserId;
    final userSnapshot = await _firestore.collection('users').doc(userId).get();
    if (userSnapshot.data()?['role'] != 'Admin') {
      throw StateError('Pengelolaan Premium hanya tersedia untuk admin.');
    }
  }

  String get _currentUserId {
    final userId = _auth.currentUser?.uid;
    if (userId == null) {
      throw StateError('Silakan login terlebih dahulu.');
    }
    return userId;
  }

  Map<String, dynamic> _serializeRequest(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final createdAt = data['createdAt'];
    final reviewedAt = data['reviewedAt'];
    final boostUntil = data['boostUntil'];
    return {
      ...data,
      'id': doc.id,
      'createdAt': createdAt is Timestamp
          ? createdAt.millisecondsSinceEpoch
          : null,
      'reviewedAt': reviewedAt is Timestamp
          ? reviewedAt.millisecondsSinceEpoch
          : null,
      if (boostUntil is Timestamp)
        'boostUntil': boostUntil.millisecondsSinceEpoch,
    };
  }

  DateTime _addCalendarMonths(DateTime date, int months) {
    final utcDate = date.toUtc();
    final targetMonth = utcDate.month + months;
    final lastDay = DateTime.utc(utcDate.year, targetMonth + 1, 0).day;
    return DateTime.utc(
      utcDate.year,
      targetMonth,
      utcDate.day > lastDay ? lastDay : utcDate.day,
      utcDate.hour,
      utcDate.minute,
      utcDate.second,
      utcDate.millisecond,
      utcDate.microsecond,
    );
  }
}
