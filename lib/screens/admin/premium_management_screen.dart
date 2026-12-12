import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../../services/premium_service.dart';
import '../../utils/theme.dart';
import '../../widgets/admin_bottom_nav_bar.dart';
import 'admin_home_screen.dart';
import 'restaurant_management_screen.dart';
import 'user_management_screen.dart';

class PremiumManagementScreen extends StatefulWidget {
  const PremiumManagementScreen({super.key});

  @override
  State<PremiumManagementScreen> createState() =>
      _PremiumManagementScreenState();
}

class _PremiumManagementScreenState extends State<PremiumManagementScreen>
    with SingleTickerProviderStateMixin {
  final PremiumService _premiumService = PremiumService();
  late final TabController _tabController;
  Map<String, dynamic>? _data;
  bool _isLoading = true;
  bool _isBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _initializeLocaleAndLoadData();
  }

  Future<void> _initializeLocaleAndLoadData() async {
    try {
      await initializeDateFormatting('id_ID');
      if (mounted) await _loadData();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(error);
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await _premiumService.getAdminData();
      if (!mounted) return;
      setState(() {
        _data = data;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(error);
        _isLoading = false;
      });
    }
  }

  String _friendlyError(Object error) {
    if (error is FirebaseException) {
      if (error.code == 'permission-denied') {
        return 'Akun admin tidak memiliki izin untuk mengakses data Premium.';
      }
      if (error.code == 'unavailable') {
        return 'Tidak dapat terhubung ke Firebase. Periksa koneksi lalu coba lagi.';
      }
      return error.message ?? 'Terjadi kesalahan saat mengakses data Premium.';
    }
    if (error is StateError || error is ArgumentError) {
      return error.toString().replaceFirst(
        RegExp(r'^(Bad state|Invalid argument): '),
        '',
      );
    }
    return 'Gagal memuat data Premium. Periksa koneksi lalu coba lagi.';
  }

  Future<void> _reviewRequest(
    String requestId,
    String decision, {
    String? rejectionReason,
  }) async {
    setState(() => _isBusy = true);
    try {
      await _premiumService.reviewRequest(
        requestId: requestId,
        decision: decision,
        rejectionReason: rejectionReason,
      );
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            decision == 'approved'
                ? 'Pembayaran disetujui dan boost diaktifkan.'
                : 'Pengajuan Premium ditolak.',
          ),
          backgroundColor: decision == 'approved' ? Colors.green : Colors.blue,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memproses pengajuan: ${_friendlyError(error)}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _promptRejectionReason(String requestId) async {
    final formKey = GlobalKey<FormState>();
    var rejectionReason = '';
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Alasan Penolakan Premium'),
        content: Form(
          key: formKey,
          child: TextFormField(
            autofocus: true,
            maxLines: 3,
            onChanged: (value) => rejectionReason = value,
            decoration: const InputDecoration(
              labelText: 'Alasan penolakan',
              hintText: 'Jelaskan alasan pengajuan ditolak',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Alasan penolakan wajib diisi.'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(dialogContext, rejectionReason.trim());
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Tolak Pengajuan'),
          ),
        ],
      ),
    );
    if (!mounted || reason == null) return;
    await _reviewRequest(requestId, 'rejected', rejectionReason: reason);
  }

  List<Map<String, dynamic>> _asMapList(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  String _formatCurrency(dynamic value) {
    final amount = value is num ? value.toInt() : 0;
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(amount);
  }

  String _formatDate(dynamic value) {
    if (value is! num) return 'Tanggal tidak tersedia';
    return DateFormat(
      'd MMM yyyy, HH:mm',
      'id_ID',
    ).format(DateTime.fromMillisecondsSinceEpoch(value.toInt()));
  }

  @override
  Widget build(BuildContext context) {
    final pendingRequests = _asMapList(_data?['pendingRequests']);
    final rejectedRequests = _asMapList(_data?['rejectedRequests']);
    final activeBoosts = _asMapList(_data?['activeBoosts']);

    return Scaffold(
      backgroundColor: const Color(0xFFEEEEEE),
      appBar: AppBar(
        title: const Text('Premium & Boost'),
        backgroundColor: AppColors.primaryOrange,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_error != null)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_error!)),
                        IconButton(
                          tooltip: 'Coba lagi',
                          onPressed: _loadData,
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                  ),
                Container(
                  color: Colors.white,
                  child: TabBar(
                    controller: _tabController,
                    labelColor: AppColors.primaryOrange,
                    unselectedLabelColor: Colors.grey,
                    indicatorColor: AppColors.primaryOrange,
                    indicatorWeight: 3,
                    labelStyle: const TextStyle(fontWeight: FontWeight.bold),
                    tabs: [
                      Tab(text: 'Verifikasi (${pendingRequests.length})'),
                      Tab(text: 'Ditolak (${rejectedRequests.length})'),
                      Tab(text: 'Boost Aktif (${activeBoosts.length})'),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildRequestList(
                        pendingRequests,
                        emptyMessage: 'Belum ada pengajuan untuk diverifikasi.',
                        showActions: true,
                      ),
                      _buildRequestList(
                        rejectedRequests,
                        emptyMessage: 'Belum ada pengajuan yang ditolak.',
                      ),
                      _buildActiveBoostList(activeBoosts),
                    ],
                  ),
                ),
              ],
            ),
      floatingActionButton: _isBusy
          ? const FloatingActionButton(
              onPressed: null,
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : null,
      bottomNavigationBar: _buildBottomNavBar(context),
    );
  }

  Widget _buildBottomNavBar(BuildContext context) {
    return AdminBottomNavBar(
      currentIndex: 3,
      onTap: (index) {
        if (index == 3) return;

        final Widget destination;
        switch (index) {
          case 0:
            destination = const AdminHomeScreen();
            break;
          case 1:
            destination = const UserManagementScreen();
            break;
          case 2:
            destination = const RestaurantManagementScreen();
            break;
          default:
            return;
        }

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => destination),
        );
      },
    );
  }

  Widget _buildEmptyCard(String message) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(message, style: const TextStyle(color: Colors.black54)),
      ),
    );
  }

  Widget _buildRequestList(
    List<Map<String, dynamic>> requests, {
    required String emptyMessage,
    bool showActions = false,
  }) {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: requests.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [_buildEmptyCard(emptyMessage)],
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: requests.length,
              itemBuilder: (context, index) =>
                  _buildRequestCard(requests[index], showActions: showActions),
            ),
    );
  }

  Widget _buildActiveBoostList(List<Map<String, dynamic>> boosts) {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: boosts.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildEmptyCard('Belum ada resto dengan boost aktif.'),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: boosts.length,
              itemBuilder: (context, index) =>
                  _buildActiveBoostCard(boosts[index]),
            ),
    );
  }

  Widget _buildRequestCard(
    Map<String, dynamic> request, {
    bool showActions = false,
  }) {
    final requestId = request['id']?.toString() ?? '';
    final proofUrl = request['paymentProofUrl']?.toString() ?? '';
    final durationMonths = request['durationMonths'] as num? ?? 1;
    final paymentMethod = switch (request['paymentMethod']) {
      'qris' => 'QRIS',
      'bank_transfer' => 'Transfer bank',
      'e_wallet' => 'E-wallet',
      _ => 'Tidak tercatat',
    };
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              request['restaurantName']?.toString() ?? 'Resto',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              '${durationMonths.toInt()} bulan • ${_formatCurrency(request['amount'])}',
            ),
            Text('Metode pembayaran: $paymentMethod'),
            Text(
              'Dikirim ${_formatDate(request['createdAt'])}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            if (!showActions) ...[
              const SizedBox(height: 4),
              Text(
                'Ditolak ${_formatDate(request['reviewedAt'])}',
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
              if (request['rejectionReason'] is String &&
                  (request['rejectionReason'] as String).trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Alasan penolakan: ${request['rejectionReason']}',
                  style: const TextStyle(color: Colors.black87),
                ),
              ],
            ],
            if (proofUrl.isNotEmpty) ...[
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => _showPaymentProof(proofUrl),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    proofUrl,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      height: 80,
                      alignment: Alignment.center,
                      color: Colors.grey.shade100,
                      child: const Text('Bukti pembayaran gagal dimuat.'),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Ketuk gambar untuk memperbesar',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
            if (showActions) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isBusy || requestId.isEmpty
                          ? null
                          : () => _promptRejectionReason(requestId),
                      child: const Text('Tolak'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isBusy || requestId.isEmpty
                          ? null
                          : () => _reviewRequest(requestId, 'approved'),
                      child: const Text('Setujui & Boost'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActiveBoostCard(Map<String, dynamic> boost) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFFFF0E5),
          child: Icon(Icons.campaign, color: AppColors.darkOrange),
        ),
        title: Text(boost['name']?.toString() ?? 'Resto'),
        subtitle: Text('Aktif sampai ${_formatDate(boost['boostUntil'])}'),
      ),
    );
  }

  void _showPaymentProof(String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: InteractiveViewer(
          child: Image.network(imageUrl, fit: BoxFit.contain),
        ),
      ),
    );
  }
}
