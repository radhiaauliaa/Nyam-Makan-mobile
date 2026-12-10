import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../services/cloudinary_service.dart';
import '../../services/premium_service.dart';
import '../../utils/theme.dart';

class PremiumManagementScreen extends StatefulWidget {
  const PremiumManagementScreen({super.key});

  @override
  State<PremiumManagementScreen> createState() =>
      _PremiumManagementScreenState();
}

class _PremiumManagementScreenState extends State<PremiumManagementScreen> {
  final PremiumService _premiumService = PremiumService();
  final ImagePicker _imagePicker = ImagePicker();
  Map<String, dynamic>? _data;
  bool _isLoading = true;
  bool _isBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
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
    if (error is FirebaseFunctionsException) {
      if (error.code == 'not-found') {
        return 'Layanan Premium belum tersedia di server. Deploy Cloud '
            'Functions ke region asia-southeast2 terlebih dahulu.';
      }
      if (error.code == 'permission-denied') {
        return 'Akun admin belum memiliki akses Premium. Pastikan custom claim '
            'admin sudah aktif dan token akun telah diperbarui.';
      }
      return error.message ?? 'Terjadi kesalahan pada layanan Premium.';
    }
    return 'Gagal memuat data Premium. Periksa koneksi lalu coba lagi.';
  }

  Future<void> _uploadQris() async {
    final pickedImage = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 90,
    );
    if (pickedImage == null || !mounted) return;

    setState(() => _isBusy = true);
    try {
      final imageUrl = await CloudinaryService.uploadImage(
        File(pickedImage.path),
        folder: 'premium_payment_settings',
      );
      if (imageUrl == null) {
        throw Exception('QRIS gagal diunggah.');
      }
      await _premiumService.setQris(imageUrl);
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('QRIS pembayaran Premium berhasil diperbarui.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengatur QRIS: ${_friendlyError(error)}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _reviewRequest(String requestId, String decision) async {
    setState(() => _isBusy = true);
    try {
      await _premiumService.reviewRequest(
        requestId: requestId,
        decision: decision,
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
    final qrisImageUrl = _data?['qrisImageUrl'] as String?;
    final pendingRequests = _asMapList(_data?['pendingRequests']);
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
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null) ...[
                    Container(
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
                    const SizedBox(height: 16),
                  ],
                  _buildQrisCard(qrisImageUrl),
                  const SizedBox(height: 20),
                  _buildSectionTitle(
                    'Menunggu verifikasi',
                    pendingRequests.length,
                  ),
                  const SizedBox(height: 10),
                  if (pendingRequests.isEmpty)
                    _buildEmptyCard('Belum ada pengajuan pembayaran.')
                  else
                    ...pendingRequests.map(_buildRequestCard),
                  const SizedBox(height: 20),
                  _buildSectionTitle('Boost aktif', activeBoosts.length),
                  const SizedBox(height: 10),
                  if (activeBoosts.isEmpty)
                    _buildEmptyCard('Belum ada resto dengan boost aktif.')
                  else
                    ...activeBoosts.map(_buildActiveBoostCard),
                ],
              ),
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
    );
  }

  Widget _buildQrisCard(String? qrisImageUrl) {
    final isConfigured = qrisImageUrl != null && qrisImageUrl.isNotEmpty;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'QRIS pembayaran Premium',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              isConfigured
                  ? 'Pemilik resto akan melihat QRIS ini saat mengajukan paket.'
                  : 'Unggah QRIS platform agar pemilik resto dapat membayar.',
              style: const TextStyle(color: Colors.black54),
            ),
            if (isConfigured) ...[
              const SizedBox(height: 12),
              Center(
                child: Image.network(
                  qrisImageUrl,
                  height: 180,
                  fit: BoxFit.contain,
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isBusy || _error != null ? null : _uploadQris,
              icon: const Icon(Icons.qr_code),
              label: Text(isConfigured ? 'Ganti QRIS' : 'Unggah QRIS'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, int count) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        CircleAvatar(
          radius: 13,
          backgroundColor: AppColors.lightOrange,
          child: Text(
            '$count',
            style: const TextStyle(
              color: AppColors.darkOrange,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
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

  Widget _buildRequestCard(Map<String, dynamic> request) {
    final requestId = request['id']?.toString() ?? '';
    final proofUrl = request['paymentProofUrl']?.toString() ?? '';
    final durationMonths = request['durationMonths'] as num? ?? 1;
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
            Text(
              'Dikirim ${_formatDate(request['createdAt'])}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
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
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isBusy || requestId.isEmpty
                        ? null
                        : () => _reviewRequest(requestId, 'rejected'),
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
