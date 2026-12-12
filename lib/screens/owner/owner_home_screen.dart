// screens/owner/owner_home_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../utils/theme.dart';
import '../../models/restaurant_model.dart';
import '../../providers/restaurant_provider.dart';
import '../../providers/auth_provider.dart';
import '../shared/profile_screen.dart';
import '../shared/restaurant_map_screen.dart';
import 'restaurant_register_screen.dart';
import 'restaurant_appeal_screen.dart';
import 'edit_restaurant_screen.dart';
import 'manage_menu_screen.dart';
import 'manage_reservation_screen.dart';
import 'view_reviews_screen.dart';
import 'payment_settings_screen.dart';
import 'manage_promo_screen.dart';
import 'premium_owner_screen.dart';
import '../../providers/notification_provider.dart';
import '../../services/in_app_notification_service.dart';
import '../../services/analytics_service.dart';
import '../shared/notifications_screen.dart';
import '../shared/auth_landing_screen.dart';

class OwnerHomeScreen extends StatefulWidget {
  const OwnerHomeScreen({super.key});

  @override
  State<OwnerHomeScreen> createState() => _OwnerHomeScreenState();
}

class _OwnerHomeScreenState extends State<OwnerHomeScreen> {
  bool _loaded = false;
  bool _statsLoading = false;
  String? _statsError;
  int? _todayReservationCount;
  int? _menuCount;
  int? _reviewCount;
  double? _averageRating;
  RestaurantProvider? _listenedRestaurantProvider;
  String? _statsRestaurantId;
  bool _statsRequestInProgress = false;
  String? _pendingStatsRestaurantId;
  Timer? _operatingStatusTimer;
  final Set<String> _timezoneBootstrapAttempts = {};
  String? _lastObservedRestaurantStatus;
  bool _loginPromptShown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final rp = Provider.of<RestaurantProvider>(context, listen: false);

      if (auth.user != null) {
        _listenedRestaurantProvider = rp;
        rp.addListener(_onRestaurantChanged);

        rp.loadCurrentRestaurant(auth.user!.id).then((_) {
          final restaurant = rp.currentRestaurant;
          if (restaurant != null && mounted) {
            _lastObservedRestaurantStatus = restaurant.status;
            if (restaurant.status == 'verified') {
              _loadDashboardStats(restaurant.id);
              _ensureRestaurantTimezoneOffset(restaurant);
            }
          }
        });

        // NOTIFICATION LISTENER
        final notifProvider = Provider.of<NotificationProvider>(
          context,
          listen: false,
        );
        notifProvider.listenToUnreadCount(auth.user!.id);
      }
      _loaded = true;
    }
  }

  void _onRestaurantChanged() {
    final provider = _listenedRestaurantProvider;
    final restaurant = provider?.currentRestaurant;
    final previousStatus = _lastObservedRestaurantStatus;
    if (restaurant != null) {
      _lastObservedRestaurantStatus = restaurant.status;
      if (previousStatus != null &&
          previousStatus != 'verified' &&
          restaurant.status == 'verified' &&
          !_loginPromptShown) {
        _loginPromptShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showLoginAgainDialog();
        });
      }
    }
    if (restaurant != null && restaurant.timeZoneOffsetMinutes == null) {
      _ensureRestaurantTimezoneOffset(restaurant);
    }
    if (provider != null &&
        !provider.isLoading &&
        restaurant != null &&
        restaurant.status == 'verified' &&
        restaurant.id != _statsRestaurantId) {
      _loadDashboardStats(restaurant.id);
    }
  }

  int _currentIndex = 0;

  // Tambahkan method ini
  void _onItemTapped(int index) {
    setState(() {
      _currentIndex = index;
    });

    if (index == 1) {
      // Menu
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const ManageMenuScreen()),
      ).then((_) {
        setState(() {
          _currentIndex = 0;
        });
      });
    } else if (index == 2) {
      // Reservasi
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => const ManageReservationScreen(),
        ),
      ).then((_) {
        setState(() {
          _currentIndex = 0;
        });
      });
    }
  }

  @override
  void initState() {
    super.initState();
    AnalyticsService.logScreenView('owner_home_screen');
    _operatingStatusTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final restaurant = _listenedRestaurantProvider?.currentRestaurant;
      if (mounted && restaurant?.isOpenOverride == null) {
        setState(() {});
      }
    });
    // Setup listener untuk ketika kembali ke screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _setupRefreshListener();
    });
  }

  void _setupRefreshListener() {
    // Listen to route changes (when returning from other screens)
    final routeObserver = ModalRoute.of(context);
    if (routeObserver != null) {
      routeObserver.addScopedWillPopCallback(() {
        return Future.value(true);
      });

      // Check if we're coming back from another screen
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          _refreshData();
        }
      });
    }
  }

  @override
  void dispose() {
    _operatingStatusTimer?.cancel();
    _listenedRestaurantProvider?.removeListener(_onRestaurantChanged);
    super.dispose();
  }

  Future<void> _refreshData() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final rp = Provider.of<RestaurantProvider>(context, listen: false);

    if (auth.user != null && rp.currentRestaurant != null) {
      await _loadDashboardStats(rp.currentRestaurant!.id);
    }
  }

  Future<void> _ensureRestaurantTimezoneOffset(Restaurant restaurant) async {
    if (restaurant.timeZoneOffsetMinutes != null ||
        !_timezoneBootstrapAttempts.add(restaurant.id)) {
      return;
    }

    try {
      await FirebaseFirestore.instance
          .collection('restaurants')
          .doc(restaurant.id)
          .update({
            'timeZoneOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
            'updatedAt': Timestamp.now(),
          });
    } catch (error) {
      _timezoneBootstrapAttempts.remove(restaurant.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan zona waktu resto: $error'),
          action: SnackBarAction(
            label: 'Coba lagi',
            onPressed: () => _ensureRestaurantTimezoneOffset(restaurant),
          ),
        ),
      );
    }
  }

  Future<void> _loadDashboardStats(String restaurantId) async {
    if (_statsRequestInProgress) {
      if (_statsRestaurantId != restaurantId) {
        _pendingStatsRestaurantId = restaurantId;
      }
      return;
    }
    _statsRequestInProgress = true;
    _statsRestaurantId = restaurantId;
    if (mounted) {
      setState(() {
        _statsLoading = true;
        _statsError = null;
      });
    }

    try {
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final tomorrowStart = todayStart.add(const Duration(days: 1));
      final firestore = FirebaseFirestore.instance;

      final results = await Future.wait([
        firestore
            .collection('reservations')
            .where('restaurantId', isEqualTo: restaurantId)
            .where(
              'date',
              isGreaterThanOrEqualTo: Timestamp.fromDate(todayStart),
            )
            .where('date', isLessThan: Timestamp.fromDate(tomorrowStart))
            .get(),
        firestore
            .collection('menus')
            .where('restaurantId', isEqualTo: restaurantId)
            .get(),
        firestore
            .collection('reviews')
            .where('restaurantId', isEqualTo: restaurantId)
            .get(),
      ]);

      final reviewDocs = results[2].docs;
      final ratings = reviewDocs
          .map((doc) => doc.data()['rating'])
          .whereType<num>()
          .map((rating) => rating.toDouble())
          .toList();
      final averageRating = ratings.isEmpty
          ? null
          : ratings.reduce((total, rating) => total + rating) / ratings.length;

      if (!mounted) return;
      setState(() {
        _todayReservationCount = results[0].docs.length;
        _menuCount = results[1].docs.length;
        _reviewCount = reviewDocs.length;
        _averageRating = averageRating;
        _statsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statsError = 'Gagal memuat statistik: $e';
        _statsLoading = false;
      });
    } finally {
      _statsRequestInProgress = false;
      final pendingRestaurantId = _pendingStatsRestaurantId;
      _pendingStatsRestaurantId = null;
      if (mounted &&
          pendingRestaurantId != null &&
          pendingRestaurantId != restaurantId) {
        _loadDashboardStats(pendingRestaurantId);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final restaurantProvider = Provider.of<RestaurantProvider>(context);
    final Restaurant? restaurant = restaurantProvider.currentRestaurant;

    if (restaurantProvider.isLoading ||
        (restaurant != null &&
            _statsLoading &&
            _todayReservationCount == null)) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (restaurant == null) {
      return _buildRegisterPrompt();
    }
    if (restaurant.status == 'pending') {
      return _buildPendingReviewScreen(restaurant);
    }
    if (restaurant.status == 'appeal_pending') {
      return _buildAppealPendingScreen(restaurant);
    }
    if (restaurant.status == 'rejected') {
      return _buildRejectedScreen(restaurant);
    }

    return _buildOwnerDashboard(context, restaurant);
  }

  Widget _buildStatusScaffold({
    required IconData icon,
    required Color color,
    required String title,
    required String message,
    List<Widget> actions = const [],
  }) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 72, color: color),
                  const SizedBox(height: 20),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade700, height: 1.5),
                  ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    ...actions,
                  ],
                  const SizedBox(height: 20),
                  TextButton.icon(
                    onPressed: () async {
                      await Provider.of<AuthProvider>(
                        context,
                        listen: false,
                      ).logout();
                      if (mounted) {
                        Navigator.pushAndRemoveUntil(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AuthLandingScreen(),
                          ),
                          (_) => false,
                        );
                      }
                    },
                    icon: const Icon(Icons.logout),
                    label: const Text('Keluar dari akun'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPendingReviewScreen(Restaurant restaurant) {
    return _buildStatusScaffold(
      icon: Icons.hourglass_top,
      color: AppColors.primaryOrange,
      title: 'Menunggu Verifikasi Admin',
      message:
          'Pendaftaran ${restaurant.name} sudah kami terima. Anda akan dapat mengelola restoran setelah tim Nyam! Makan menyelesaikan verifikasi.',
    );
  }

  Widget _buildAppealPendingScreen(Restaurant restaurant) {
    return _buildStatusScaffold(
      icon: Icons.rate_review_outlined,
      color: Colors.blue,
      title: 'Banding Sedang Ditinjau',
      message:
          'Sanggahan untuk ${restaurant.name} sudah dikirim. Tunggu hasil peninjauan admin sebelum mengubah data lainnya.',
    );
  }

  Widget _buildRejectedScreen(Restaurant restaurant) {
    final actions = <Widget>[];
    if (restaurant.canEditAfterRejection) {
      actions.add(
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const EditRestaurantScreen()),
            ),
            icon: const Icon(Icons.edit),
            label: const Text('Edit Data Restoran'),
          ),
        ),
      );
    }
    if (restaurant.canAppeal) {
      actions.add(
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RestaurantAppealScreen(restaurant: restaurant),
              ),
            ),
            icon: const Icon(Icons.gavel),
            label: const Text('Ajukan Banding'),
          ),
        ),
      );
    }

    final isFinal = restaurant.rejectionCount >= 2;
    return _buildStatusScaffold(
      icon: Icons.cancel_outlined,
      color: Colors.red,
      title: isFinal
          ? 'Pendaftaran Restoran Ditolak'
          : 'Permohonan Pendaftaran Ditolak',
      message: [
        if (isFinal)
          'Pengajuan telah ditolak setelah peninjauan kedua. Keputusan ini final.'
        else
          'Admin belum dapat menyetujui pendaftaran ${restaurant.name}.',
        if ((restaurant.rejectionReason ?? '').isNotEmpty)
          'Alasan admin: ${restaurant.rejectionReason}',
      ].join('\n\n'),
      actions: actions,
    );
  }

  Future<void> _showLoginAgainDialog() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pendaftaran Disetujui'),
        content: const Text(
          'Restoran Anda telah disetujui admin. Silakan login ulang untuk mulai menggunakan fitur pemilik restoran.',
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Provider.of<AuthProvider>(context, listen: false).logout();
              if (!mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const AuthLandingScreen()),
                (_) => false,
              );
            },
            child: const Text('Login Ulang'),
          ),
        ],
      ),
    );
  }

  // Hapus parameter context karena sudah ada di class
  Widget _buildRegisterPrompt() {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Logo atau icon
              const Icon(
                Icons.restaurant,
                size: 80,
                color: AppColors.primaryOrange,
              ),
              const SizedBox(height: 24),

              // Title
              const Text(
                'Kelola Resto Mu',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 8),

              const Text(
                'Daftar sebagai Merchant',
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 24),

              // Description
              const Text(
                'Bergabunglah dengan Nyam! Makaan untuk mengelola restoran Anda secara digital',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 32),

              // Tombol Daftar
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const RestaurantRegisterScreen(),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryOrange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Daftarkan Resto',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // TAMBAHKAN parameter context
  Widget _buildOwnerDashboard(BuildContext context, Restaurant restaurant) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEEEEE),
      body: RefreshIndicator(
        onRefresh: _refreshData,
        child: Column(
          children: [
            // Header dengan background orange curved
            _buildHeader(context, restaurant),

            // Content
            Expanded(
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Stats Grid - dipindah ke atas
                    _buildStatsGridNew(),
                    const SizedBox(height: 16),

                    _buildPremiumEntry(context, restaurant),
                    const SizedBox(height: 16),

                    // Restaurant Info Card - DESAIN BARU
                    _buildRestaurantInfoCardNew(restaurant),
                    const SizedBox(height: 24),

                    // Action Buttons
                    _buildActionButtonsNew(context),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavBar(0),
    );
  }

  Widget _buildPremiumEntry(BuildContext context, Restaurant restaurant) {
    final isPremiumActive =
        restaurant.boostUntil?.isAfter(DateTime.now()) ?? false;
    final canUsePremium = restaurant.status == 'verified';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF31204F), Color(0xFF503B78)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF31204F).withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFD166).withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.workspace_premium,
              color: Color(0xFFFFD166),
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Premium & Boost',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  !canUsePremium
                      ? 'Tersedia setelah resto terverifikasi'
                      : isPremiumActive
                      ? 'Boost aktif untuk ${restaurant.name}'
                      : 'Promosikan resto agar lebih mudah ditemukan',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Buka Premium & Boost',
            icon: const Icon(
              Icons.arrow_forward_ios,
              color: Color(0xFFFFD166),
              size: 18,
            ),
            onPressed: canUsePremium
                ? () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            PremiumOwnerScreen(restaurant: restaurant),
                      ),
                    );
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, Restaurant restaurant) {
    final userId = Provider.of<AuthProvider>(context, listen: false).user?.id;

    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: MediaQuery.of(context).padding.top + 20,
        bottom: 30,
      ),
      decoration: const BoxDecoration(
        color: AppColors.primaryOrange,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Logo
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/nyam_makaan.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kelola Resto Mu',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      restaurant.name,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFFFFE4D6),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  // Notification Badge with FCM
                  if (userId != null)
                    StreamBuilder<int>(
                      stream: InAppNotificationService.getUnreadNotificationsCount(
                        userId,
                      ),
                      builder: (context, snapshot) {
                        final unreadCount = snapshot.data ?? 0;
                        return Stack(
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.notifications_none,
                                color: Colors.white,
                              ),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        NotificationsScreen(userId: userId),
                                  ),
                                );
                              },
                            ),
                            if (unreadCount > 0)
                              Positioned(
                                right: 8,
                                top: 8,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Colors.red,
                                    shape: BoxShape.circle,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 16,
                                    minHeight: 16,
                                  ),
                                  child: Text(
                                    unreadCount > 99 ? '99+' : '$unreadCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  IconButton(
                    icon: const Icon(Icons.person, color: Colors.white),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const ProfileScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRestaurantInfoCardNew(Restaurant restaurant) {
    final isPremiumActive =
        restaurant.boostUntil?.isAfter(DateTime.now()) ?? false;
    return Stack(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withValues(alpha: 0.2),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF31204F),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.workspace_premium,
                      color: Color(0xFFFFD166),
                      size: 14,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isPremiumActive ? 'PREMIUM AKTIF' : 'PREMIUM & BOOST',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Restaurant Name and Location
              Text(
                restaurant.name,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 4),
              _buildAddressSmart(restaurant.address),
              const SizedBox(height: 4),
              Text(
                restaurant.categories.isNotEmpty
                    ? restaurant.categories.join(', ')
                    : 'Tidak ada kategori',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[600],
                  fontStyle: FontStyle.italic,
                ),
              ),

              const SizedBox(height: 16),

              // Status and Rating Row
              Row(
                children: [
                  // Status
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Status',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _getStatusColor(restaurant.status),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _getStatusText(restaurant.status),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const Spacer(),

                  if ((_averageRating ?? 0) > 0 || (_reviewCount ?? 0) > 0)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'Rating',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (_averageRating != null)
                              const Icon(
                                Icons.star,
                                color: Colors.amber,
                                size: 16,
                              ),
                            const SizedBox(width: 4),
                            if (_averageRating != null)
                              Text(
                                _averageRating!.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            const SizedBox(width: 4),
                            if ((_reviewCount ?? 0) > 0)
                              Text(
                                '($_reviewCount ulasan)',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                ],
              ),

              const SizedBox(height: 16),

              // Map Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            RestaurantMapScreen(restaurant: restaurant),
                      ),
                    );
                  },
                  icon: const Icon(Icons.map_outlined, size: 16),
                  label: const Text(
                    'Lihat Map',
                    style: TextStyle(fontSize: 14),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.brown,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Status Restoran (Buka/Tutup)
              _buildRestaurantStatusToggle(restaurant),
            ],
          ),
        ),
        // Icon Edit di pojok kanan atas
        Positioned(
          top: 8,
          right: 8,
          child: IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => EditRestaurantScreen()),
              );
            },
            icon: const Icon(Icons.edit, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.primaryOrange,
              padding: const EdgeInsets.all(8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: Colors.grey.withValues(alpha: 0.3)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAddressSmart(String address) {
    // Ambil bagian pertama alamat (biasanya jalan)
    final parts = address.split(',');

    if (parts.length >= 2) {
      // Ambil hanya jalan dan kecamatan
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${parts[0].trim()}, ${parts[1].trim()}',
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
          Text(
            parts.sublist(2).join(', '),
            style: TextStyle(fontSize: 12, color: Colors.grey[500]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      );
    } else {
      // Jika alamat pendek, tampilkan langsung
      return Text(
        address,
        style: TextStyle(fontSize: 14, color: Colors.grey[600]),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
  }

  // DESAIN BARU Stats Grid seperti gambar 2 - compact horizontal dalam 1 card
  Widget _buildStatsGridNew() {
    if (_statsError != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              _statsError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),
            TextButton(
              onPressed: _statsLoading || _statsRestaurantId == null
                  ? null
                  : () => _loadDashboardStats(_statsRestaurantId!),
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }

    if (_statsLoading ||
        _todayReservationCount == null ||
        _menuCount == null ||
        _reviewCount == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          _buildStatItemNew(
            'Reservasi Hari Ini',
            '$_todayReservationCount',
            Icons.event_available,
          ),
          const SizedBox(width: 8),
          _buildStatItemNew(
            'Jumlah Menu',
            '$_menuCount',
            Icons.restaurant_menu,
          ),
          const SizedBox(width: 8),
          _buildStatItemNew('Jumlah Ulasan', '$_reviewCount', Icons.reviews),
          const SizedBox(width: 8),
          _buildStatItemNew(
            'Rating',
            _averageRating?.toStringAsFixed(1) ?? '-',
            Icons.star,
          ),
        ],
      ),
    );
  }

  Widget _buildStatItemNew(String title, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.primaryOrange, size: 20),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: const TextStyle(fontSize: 9, color: Colors.grey),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // DESAIN BARU Action Buttons seperti gambar 2
  Widget _buildActionButtonsNew(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Kelola Menu Button (seperti yang diminta)
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => ManageMenuScreen()),
              );
            },
            icon: const Icon(Icons.restaurant_menu),
            label: const Text('Kelola Menu'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryOrange,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Grid untuk tombol lainnya
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.8,
          children: [
            _buildActionButtonNew(
              context,
              'Lihat Ulasan',
              Icons.reviews,
              AppColors.primaryOrange,
              () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => ViewReviewsScreen()),
                );
              },
            ),
            _buildActionButtonNew(
              context,
              'Reservasi',
              Icons.event_seat,
              Colors.purple,
              () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ManageReservationScreen(),
                  ),
                );
              },
            ),
            _buildActionButtonNew(
              context,
              'Pembayaran',
              Icons.payment,
              Colors.green,
              () {
                final restaurantProvider = Provider.of<RestaurantProvider>(
                  context,
                  listen: false,
                );
                final restaurant = restaurantProvider.currentRestaurant;
                if (restaurant != null) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          PaymentSettingsScreen(restaurant: restaurant),
                    ),
                  );
                }
              },
            ),
            _buildActionButtonNew(
              context,
              'Kelola Promo',
              Icons.local_offer,
              Colors.amber.shade800,
              () {
                final restaurantProvider = Provider.of<RestaurantProvider>(
                  context,
                  listen: false,
                );
                final restaurant = restaurantProvider.currentRestaurant;
                if (restaurant != null) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          ManagePromoScreen(restaurant: restaurant),
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Data restoran belum dimuat')),
                  );
                }
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButtonNew(
    BuildContext context,
    String title,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: color,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNavBar(int currentIndex) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.primaryOrange,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(30),
          topRight: Radius.circular(30),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            spreadRadius: 0,
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(Icons.home, 'Home', 0, currentIndex),
              _buildNavItem(Icons.restaurant_menu, 'Menu', 1, currentIndex),
              _buildNavItem(Icons.event_seat, 'Reservasi', 2, currentIndex),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    IconData icon,
    String label,
    int index,
    int currentIndex,
  ) {
    final isSelected = index == currentIndex;
    return InkWell(
      onTap: () {
        if (index != currentIndex) {
          _onItemTapped(index);
        }
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: isSelected
                ? Colors.white
                : Colors.white.withValues(alpha: 0.5),
            size: 24,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isSelected
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.5),
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  // Widget untuk toggle status buka/tutup
  Widget _buildRestaurantStatusToggle(Restaurant restaurant) {
    final isOpen = restaurant.effectiveIsOpen;
    final openButtonLabel = restaurant.isOpenOverride == false
        ? 'Ikuti Jadwal'
        : 'Buka';
    final closeButtonLabel = restaurant.isOpenOverride == true
        ? 'Ikuti Jadwal'
        : 'Tutup';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Status Restoran',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _toggleRestaurantStatus(restaurant, true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: isOpen == true
                          ? Colors.green
                          : isOpen == false
                          ? Colors.red
                          : Colors.grey[200],
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Text(
                        openButtonLabel,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isOpen == true
                              ? Colors.white
                              : Colors.grey[600],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => _toggleRestaurantStatus(restaurant, false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: isOpen == false ? Colors.red : Colors.grey[200],
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Text(
                        closeButtonLabel,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isOpen == false
                              ? Colors.white
                              : Colors.grey[600],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isOpen == null
                    ? Icons.help_outline
                    : isOpen == true
                    ? Icons.check_circle
                    : Icons.cancel,
                size: 16,
                color: isOpen == null
                    ? Colors.grey
                    : isOpen == true
                    ? Colors.green
                    : Colors.red,
              ),
              const SizedBox(width: 4),
              Text(
                isOpen == null
                    ? 'Status belum diatur'
                    : isOpen == true
                    ? 'Restoran Anda sedang buka'
                    : 'Restoran Anda sedang tutup',
                style: TextStyle(
                  fontSize: 12,
                  color: isOpen == null
                      ? Colors.grey
                      : isOpen == true
                      ? Colors.green
                      : Colors.red,
                ),
              ),
            ],
          ),
          if (restaurant.isOpenOverride != null) ...[
            const SizedBox(height: 6),
            Text(
              'Status diubah manual. Tekan "Ikuti Jadwal" untuk kembali '
              'menggunakan jam operasional yang sudah diatur.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.blueGrey),
            ),
          ] else if (isOpen == null) ...[
            const SizedBox(height: 6),
            Text(
              'Atur jam buka dan tutup dengan format HH:mm di Edit Resto.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.red.shade700),
            ),
          ] else ...[
            const SizedBox(height: 6),
            const Text(
              'Status mengikuti jadwal jam buka dan tutup resto.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.blueGrey),
            ),
          ],
        ],
      ),
    );
  }

  // Method untuk toggle status buka/tutup
  Future<void> _toggleRestaurantStatus(
    Restaurant restaurant,
    bool isOpen,
  ) async {
    final isResumingSchedule =
        restaurant.isOpenOverride != null &&
        isOpen != restaurant.isOpenOverride;
    final scheduledStatus = restaurant.scheduledIsOpenAt(DateTime.now());
    final bool? nextOverride = isResumingSchedule
        ? null
        : restaurant.isOpenOverride ??
              (isOpen == scheduledStatus ? null : isOpen);

    if (nextOverride == restaurant.isOpenOverride &&
        isOpen == restaurant.effectiveIsOpen) {
      return;
    }

    try {
      await FirebaseFirestore.instance
          .collection('restaurants')
          .doc(restaurant.id)
          .update({
            'isOpenOverride': nextOverride,
            'isOpen': nextOverride ?? scheduledStatus,
            'updatedAt': Timestamp.now(),
          });

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            contentPadding: const EdgeInsets.all(24),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Status Berhasil Diubah',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  isResumingSchedule
                      ? 'Pengaturan manual dimatikan. Resto kembali mengikuti jam operasional yang sudah diatur.'
                      : 'Status resto sekarang ${isOpen ? 'BUKA' : 'TUTUP'}. Tekan "Ikuti Jadwal" jika ingin kembali menggunakan jam operasional yang sudah diatur.',
                  style: const TextStyle(
                    color: AppColors.primaryOrange,
                    fontSize: 14,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text(
                      'OKE',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengubah status: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'verified':
        return Colors.green;
      case 'pending':
        return AppColors.primaryOrange;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'verified':
        return 'Terverifikasi';
      case 'pending':
        return 'Menunggu Verifikasi';
      case 'rejected':
        return 'Ditolak';
      default:
        return status.isEmpty ? 'Status tidak tersedia' : status;
    }
  }
}
