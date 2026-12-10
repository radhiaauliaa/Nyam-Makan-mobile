// models/restaurant_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class Restaurant {
  final String id;
  final String name;
  final String address;
  final String category;
  final double rating;
  final int totalReviews;
  final double distance; // in km
  final int estimatedTime; // minutes
  final int discount;
  final String? imageUrl;
  final String phone;
  final String openTime;
  final String closeTime;
  final String description;

  // Extended fields used across app
  final String status; // pending, verified, rejected
  final String? rejectionReason;
  final String? rejectionReasonCode;
  final int rejectionCount;
  final String? appealMessage;
  final String? appealStatus;
  final List<String> images;
  final String? ownerId;
  final String? ownerEmail; // Email pemilik resto untuk notifikasi
  final String? owner; // Nama pemilik resto
  final List<String> categories;
  final Map<String, dynamic>? priceRange;
  final Map<String, dynamic>? openingHours;
  final GeoPoint? location;
  final String? license;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  // Managed outside owner restaurant edits; intentionally omitted from toMap().
  final DateTime? boostUntil;

  // Payment info for reservations
  final String? accountName; // Nama pemilik rekening
  final String? accountNumber; // Nomor rekening
  final String? bankName; // Nama bank
  final String? qrisImageUrl; // URL gambar QRIS

  // Restaurant operation status
  final bool? isOpen;
  final bool? isOpenOverride;
  final int? timeZoneOffsetMinutes;
  final bool acceptsReservations;

  Restaurant({
    required this.id,
    required this.name,
    required this.address,
    this.category = '',
    this.rating = 0.0,
    this.totalReviews = 0,
    this.distance = 0.0,
    this.estimatedTime = 0,
    this.discount = 0,
    this.imageUrl,
    this.phone = '',
    this.openTime = '',
    this.closeTime = '',
    this.description = '',
    this.status = 'pending',
    this.rejectionReason,
    this.rejectionReasonCode,
    this.rejectionCount = 0,
    this.appealMessage,
    this.appealStatus,
    this.images = const [],
    this.ownerId,
    this.ownerEmail,
    this.owner,
    this.categories = const [],
    this.priceRange,
    this.openingHours,
    this.location,
    this.license,
    this.createdAt,
    this.updatedAt,
    this.boostUntil,
    this.accountName,
    this.accountNumber,
    this.bankName,
    this.qrisImageUrl,
    this.isOpen,
    this.isOpenOverride,
    this.timeZoneOffsetMinutes,
    this.acceptsReservations = false,
  });

  factory Restaurant.fromMap(Map<String, dynamic> map) {
    List<String> images = [];
    if (map['images'] != null) {
      if (map['images'] is List) {
        try {
          images = List<String>.from(
            map['images'].map((item) => item.toString()),
          );
        } catch (_) {
          images = [];
        }
      }
    }

    String? imageUrl = map['imageUrl'];
    if (imageUrl == null && images.isNotEmpty) {
      imageUrl = images.first;
    }

    List<String> categories = [];
    if (map['categories'] != null && map['categories'] is List) {
      categories = List<String>.from(
        map['categories'].map((item) => item.toString()),
      );
    } else if (map['category'] != null) {
      categories = [map['category'].toString()];
    }

    Map<String, dynamic>? priceRange;
    if (map['priceRange'] != null && map['priceRange'] is Map) {
      priceRange = Map<String, dynamic>.from(map['priceRange']);
    }

    Map<String, dynamic>? openingHours;
    if (map['openingHours'] != null && map['openingHours'] is Map) {
      openingHours = Map<String, dynamic>.from(map['openingHours']);
    }

    final storedOpenTime = map['openTime']?.toString() ?? '';
    final storedCloseTime = map['closeTime']?.toString() ?? '';
    final openTime = storedOpenTime.trim().isNotEmpty
        ? storedOpenTime
        : openingHours?['open']?.toString() ?? '';
    final closeTime = storedCloseTime.trim().isNotEmpty
        ? storedCloseTime
        : openingHours?['close']?.toString() ?? '';

    return Restaurant(
      id: map['id'] ?? '',
      name: map['name']?.toString() ?? '',
      address: map['address'] ?? '',
      category: categories.isNotEmpty
          ? categories.first
          : (map['category']?.toString() ?? ''),
      rating: (map['rating'] as num?)?.toDouble() ?? 0,
      totalReviews: (map['totalReviews'] as num?)?.toInt() ?? 0,
      distance: (map['distance'] ?? 0.0).toDouble(),
      estimatedTime: (map['estimatedTime'] as num?)?.toInt() ?? 0,
      discount: (map['discount'] as num?)?.toInt() ?? 0,
      imageUrl: imageUrl,
      phone: map['phone'] ?? '',
      openTime: openTime,
      closeTime: closeTime,
      description: map['description'] ?? '',
      status: map['status']?.toString() ?? '',
      rejectionReason: map['rejectionReason']?.toString(),
      rejectionReasonCode: map['rejectionReasonCode']?.toString(),
      rejectionCount: (map['rejectionCount'] as num?)?.toInt() ?? 0,
      appealMessage: map['appealMessage']?.toString(),
      appealStatus: map['appealStatus']?.toString(),
      images: images,
      ownerId: map['ownerId'],
      ownerEmail: map['ownerEmail'],
      owner: map['owner'],
      categories: categories,
      priceRange: priceRange,
      openingHours: openingHours,
      location: map['location'],
      license: map['license'],
      createdAt: map['createdAt'] is Timestamp
          ? (map['createdAt'] as Timestamp).toDate()
          : null,
      updatedAt: map['updatedAt'] is Timestamp
          ? (map['updatedAt'] as Timestamp).toDate()
          : null,
      boostUntil: map['boostUntil'] is Timestamp
          ? (map['boostUntil'] as Timestamp).toDate()
          : DateTime.tryParse(map['boostUntil']?.toString() ?? ''),
      accountName: map['accountName'],
      accountNumber: map['accountNumber'],
      bankName: map['bankName'],
      qrisImageUrl: map['qrisImageUrl'],
      isOpen: map['isOpen'] is bool ? map['isOpen'] as bool : null,
      isOpenOverride: map.containsKey('isOpenOverride')
          ? map['isOpenOverride'] is bool
                ? map['isOpenOverride'] as bool
                : null
          : map['operatingStatusMode'] == 'manual' && map['isOpen'] is bool
          ? map['isOpen'] as bool
          : null,
      timeZoneOffsetMinutes: (map['timeZoneOffsetMinutes'] as num?)?.toInt(),
      acceptsReservations: map['acceptsReservations'] == true,
    );
  }

  // Create Restaurant from Firestore DocumentSnapshot - PERBAIKI
  factory Restaurant.fromFirestore(DocumentSnapshot doc) {
    final Map<String, dynamic> map = {};

    if (doc.exists) {
      final data = doc.data() as Map<String, dynamic>?;
      if (data != null) {
        map.addAll(data);
      }
    }

    map['id'] = doc.id;

    // Debug Firestore data
    print('🔥 Firestore Document Data:');
    print('   Document ID: ${doc.id}');
    print('   Data: ${doc.data()}');

    // Handle location conversion jika diperlukan
    if (map['location'] is Map) {
      final loc = map['location'] as Map<String, dynamic>;
      if (loc.containsKey('latitude') && loc.containsKey('longitude')) {
        map['location'] = GeoPoint(
          (loc['latitude'] as num).toDouble(),
          (loc['longitude'] as num).toDouble(),
        );
      }
    }

    return Restaurant.fromMap(map);
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'address': address,
      'category': category,
      'rating': rating,
      'totalReviews': totalReviews,
      'distance': distance,
      'estimatedTime': estimatedTime,
      'discount': discount,
      'imageUrl': imageUrl,
      'phone': phone,
      'openTime': openTime,
      'closeTime': closeTime,
      'description': description,
      'status': status,
      'rejectionReason': rejectionReason,
      'rejectionReasonCode': rejectionReasonCode,
      'rejectionCount': rejectionCount,
      'appealMessage': appealMessage,
      'appealStatus': appealStatus,
      'images': images,
      'ownerId': ownerId,
      'ownerEmail': ownerEmail,
      'owner': owner,
      'categories': categories,
      'priceRange': priceRange,
      'openingHours': openingHours,
      'location': location,
      'license': license,
      'createdAt': createdAt != null ? Timestamp.fromDate(createdAt!) : null,
      'updatedAt': updatedAt != null ? Timestamp.fromDate(updatedAt!) : null,
      'accountName': accountName,
      'accountNumber': accountNumber,
      'bankName': bankName,
      'qrisImageUrl': qrisImageUrl,
      'isOpen': isOpen,
      'isOpenOverride': isOpenOverride,
      'timeZoneOffsetMinutes': timeZoneOffsetMinutes,
      'acceptsReservations': acceptsReservations,
    };
  }

  // Helper getter untuk kompatibilitas
  String get mainImageUrl =>
      imageUrl ?? (images.isNotEmpty ? images.first : '');

  bool get canAppeal =>
      status == 'rejected' &&
      rejectionCount == 1 &&
      appealStatus != 'pending' &&
      (rejectionReasonCode == 'location_unverified' ||
          rejectionReasonCode == 'data_invalid' ||
          rejectionReasonCode == 'other');

  bool get canEditAfterRejection =>
      status == 'rejected' &&
      rejectionCount == 1 &&
      rejectionReasonCode == 'incomplete_information';

  bool? get effectiveIsOpen {
    return isOpenOverride ?? scheduledIsOpenAt(DateTime.now());
  }

  bool? scheduledIsOpenAt(DateTime now) {
    final open = _parseMinutes(openTime);
    final close = _parseMinutes(closeTime);
    if (open == null || close == null) return null;

    if (timeZoneOffsetMinutes == null) return null;
    final restaurantLocalTime =
        now.toUtc().add(Duration(minutes: timeZoneOffsetMinutes!));
    final minuteOfDay =
        restaurantLocalTime.hour * 60 + restaurantLocalTime.minute;
    if (open == close) return null;
    if (open < close) {
      return minuteOfDay >= open && minuteOfDay < close;
    }
    return minuteOfDay >= open || minuteOfDay < close;
  }

  bool? isOpenAt(DateTime now) {
    return isOpenOverride ?? scheduledIsOpenAt(now);
  }

  static int? _parseMinutes(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return null;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      return null;
    }
    return hour * 60 + minute;
  }

  // Constructor untuk registrasi
  factory Restaurant.forRegistration({
    required String name,
    required String address,
    required String phone,
    required String description,
    required List<String> images,
    required Map<String, String> openingHours,
    required List<String> categories,
    required Map<String, double> priceRange,
    required String license,
    required String ownerId,
    required GeoPoint location,
  }) {
    return Restaurant(
      id: '',
      name: name,
      address: address,
      phone: phone,
      description: description,
      images: images,
      openingHours: openingHours,
      categories: categories,
      priceRange: priceRange,
      license: license,
      ownerId: ownerId,
      location: location,
      status: 'pending',
      rating: 0,
      totalReviews: 0,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      // Set default values untuk field lainnya
      category: categories.isNotEmpty ? categories.first : '',
      distance: 0.0,
      estimatedTime: 0,
      discount: 0,
      openTime: openingHours['open'] ?? '',
      closeTime: openingHours['close'] ?? '',
      timeZoneOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
    );
  }

  // CopyWith method for updating fields
  Restaurant copyWith({
    String? id,
    String? name,
    String? address,
    String? category,
    double? rating,
    int? totalReviews,
    double? distance,
    int? estimatedTime,
    int? discount,
    String? imageUrl,
    String? phone,
    String? openTime,
    String? closeTime,
    String? description,
    String? status,
    String? rejectionReason,
    String? rejectionReasonCode,
    int? rejectionCount,
    String? appealMessage,
    String? appealStatus,
    List<String>? images,
    String? ownerId,
    List<String>? categories,
    Map<String, dynamic>? priceRange,
    Map<String, dynamic>? openingHours,
    GeoPoint? location,
    String? license,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? boostUntil,
    String? accountName,
    String? accountNumber,
    String? bankName,
    String? qrisImageUrl,
    bool? isOpen,
    bool? isOpenOverride,
    int? timeZoneOffsetMinutes,
    bool? acceptsReservations,
  }) {
    return Restaurant(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      category: category ?? this.category,
      rating: rating ?? this.rating,
      totalReviews: totalReviews ?? this.totalReviews,
      distance: distance ?? this.distance,
      estimatedTime: estimatedTime ?? this.estimatedTime,
      discount: discount ?? this.discount,
      imageUrl: imageUrl ?? this.imageUrl,
      phone: phone ?? this.phone,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
      description: description ?? this.description,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      rejectionReasonCode: rejectionReasonCode ?? this.rejectionReasonCode,
      rejectionCount: rejectionCount ?? this.rejectionCount,
      appealMessage: appealMessage ?? this.appealMessage,
      appealStatus: appealStatus ?? this.appealStatus,
      images: images ?? this.images,
      ownerId: ownerId ?? this.ownerId,
      categories: categories ?? this.categories,
      priceRange: priceRange ?? this.priceRange,
      openingHours: openingHours ?? this.openingHours,
      location: location ?? this.location,
      license: license ?? this.license,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      boostUntil: boostUntil ?? this.boostUntil,
      accountName: accountName ?? this.accountName,
      accountNumber: accountNumber ?? this.accountNumber,
      bankName: bankName ?? this.bankName,
      qrisImageUrl: qrisImageUrl ?? this.qrisImageUrl,
      isOpen: isOpen ?? this.isOpen,
      isOpenOverride: isOpenOverride ?? this.isOpenOverride,
      timeZoneOffsetMinutes:
          timeZoneOffsetMinutes ?? this.timeZoneOffsetMinutes,
      acceptsReservations: acceptsReservations ?? this.acceptsReservations,
    );
  }
}
