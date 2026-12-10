import 'dart:io';

import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../models/restaurant_model.dart';
import '../../services/cloudinary_service.dart';
import '../../services/premium_service.dart';

class PremiumOwnerScreen extends StatefulWidget {
  final Restaurant restaurant;

  const PremiumOwnerScreen({super.key, required this.restaurant});

  @override
  State<PremiumOwnerScreen> createState() => _PremiumOwnerScreenState();
}

class _PremiumOwnerScreenState extends State<PremiumOwnerScreen> {
  static const Map<int, int> _prices = {
    1: 15000,
    3: 42000,
    6: 78000,
    12: 144000,
  };

  final PremiumService _premiumService = PremiumService();
  final ImagePicker _imagePicker = ImagePicker();
  Map<String, dynamic>? _premiumData;
  File? _paymentProof;
  int _selectedDuration = 1;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPremiumData();
  }

  Future<void> _loadPremiumData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await _premiumService.getOwnerPremiumData(
        widget.restaurant.id,
      );
      if (!mounted) return;
      setState(() {
        _premiumData = data;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(error, loading: true);
        _isLoading = false;
      });
    }
  }

  String _friendlyError(Object error, {bool loading = false}) {
    if (error is FirebaseFunctionsException) {
      if (error.code == 'not-found') {
        return 'Layanan Premium belum tersedia di server. Admin perlu '
            'men-deploy Cloud Functions ke region asia-southeast2.';
      }
      if (error.code == 'permission-denied') {
        return 'Akun ini tidak memiliki izin untuk mengakses layanan Premium.';
      }
      if (error.code == 'failed-precondition') {
        return error.message ?? 'Syarat Premium belum terpenuhi.';
      }
      if (error.code == 'unavailable') {
        return 'Layanan Premium tidak dapat dijangkau. Periksa koneksi lalu coba lagi.';
      }
      return error.message ?? 'Terjadi kesalahan pada layanan Premium.';
    }
    return loading
        ? 'Gagal memuat informasi Premium. Periksa koneksi lalu coba lagi.'
        : 'Permintaan Premium gagal. Periksa koneksi lalu coba lagi.';
  }

  Future<void> _startTrial() async {
    setState(() => _isSubmitting = true);
    try {
      await _premiumService.startTrial(widget.restaurant.id);
      await _loadPremiumData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Free trial Premium aktif selama 7 hari.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Free trial tidak dapat diaktifkan: ${_friendlyError(error)}',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _choosePaymentProof() async {
    final pickedImage = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (pickedImage == null || !mounted) return;
    setState(() => _paymentProof = File(pickedImage.path));
  }

  Future<void> _submitPaymentProof() async {
    final proof = _paymentProof;
    if (proof == null) return;

    setState(() => _isSubmitting = true);
    try {
      final proofUrl = await CloudinaryService.uploadImage(
        proof,
        folder: 'premium_payment_proofs/${widget.restaurant.id}',
      );
      if (proofUrl == null) {
        throw Exception('Bukti pembayaran gagal diunggah.');
      }

      await _premiumService.submitRequest(
        restaurantId: widget.restaurant.id,
        durationMonths: _selectedDuration,
        paymentProofUrl: proofUrl,
      );
      if (!mounted) return;
      setState(() => _paymentProof = null);
      await _loadPremiumData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bukti terkirim. Menunggu verifikasi admin.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pengajuan Premium gagal: ${_friendlyError(error)}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  DateTime? _dateFromMillis(dynamic value) {
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }
    return null;
  }

  String _formatCurrency(int amount) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(amount);
  }

  @override
  Widget build(BuildContext context) {
    final premiumData = _premiumData;
    final qrisImageUrl = premiumData?['qrisImageUrl'] as String?;
    final boostUntil = _dateFromMillis(premiumData?['boostUntil']);
    final isPremiumActive =
        boostUntil != null && boostUntil.isAfter(DateTime.now());
    final trialUsed = premiumData?['trialUsed'] == true;
    final latestRequest = premiumData?['latestRequest'] is Map
        ? Map<String, dynamic>.from(premiumData!['latestRequest'] as Map)
        : null;
    final hasPendingRequest = latestRequest?['status'] == 'pending_review';

    return Scaffold(
      backgroundColor: const Color(0xFFEEEEEE),
      appBar: AppBar(
        title: const Text('Premium & Boost'),
        backgroundColor: const Color(0xFF31204F),
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadPremiumData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null) ...[
                    _buildErrorCard(_error!),
                    const SizedBox(height: 16),
                  ],
                  _buildIntroCard(),
                  const SizedBox(height: 16),
                  _buildBenefitsCard(),
                  const SizedBox(height: 16),
                  if (isPremiumActive) ...[
                    _buildActiveCard(boostUntil),
                    const SizedBox(height: 16),
                  ],
                  if (!trialUsed && !isPremiumActive) ...[
                    _buildTrialCard(),
                    const SizedBox(height: 16),
                  ],
                  _buildPackageCard(),
                  const SizedBox(height: 16),
                  _buildPaymentCard(
                    qrisImageUrl: qrisImageUrl,
                    latestRequest: latestRequest,
                    hasPendingRequest: hasPendingRequest,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildErrorCard(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red),
          const SizedBox(width: 8),
          Expanded(child: Text(message)),
          IconButton(
            tooltip: 'Coba lagi',
            onPressed: _loadPremiumData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }

  Widget _buildIntroCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Buat resto lebih mudah ditemukan',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 8),
          Text(
            'Resto Premium berkesempatan tampil di bagian Rekomendasi Resto '
            'dengan label Iklan selama masa boost aktif.',
            style: TextStyle(color: Colors.black54, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildBenefitsCard() {
    const benefits = [
      (
        Icons.campaign_outlined,
        'Rekomendasi Resto',
        'Resto berkesempatan tampil di bagian rekomendasi pada halaman pengguna.',
      ),
      (
        Icons.ads_click,
        'Label iklan yang transparan',
        'Resto boost ditandai sebagai Iklan agar jelas bagi pengguna.',
      ),
      (
        Icons.near_me_outlined,
        'Urutan relevan dengan lokasi',
        'Resto boost yang lebih dekat mendapat prioritas tampil lebih awal.',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Benefit Premium',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          ...benefits.map(
            (benefit) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(benefit.$1, color: const Color(0xFF503B78)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          benefit.$2,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          benefit.$3,
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Text(
            'Boost meningkatkan peluang dilihat, tetapi tidak menjamin posisi '
            'pertama atau jumlah pesanan.',
            style: TextStyle(
              color: Colors.black54,
              fontSize: 12,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveCard(DateTime boostUntil) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.workspace_premium, color: Colors.green.shade700, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Premium aktif sampai ${DateFormat('d MMM yyyy', 'id_ID').format(boostUntil)}',
              style: TextStyle(
                color: Colors.green.shade900,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrialCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF31204F), Color(0xFF503B78)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Coba gratis 7 hari',
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Trial hanya tersedia satu kali untuk setiap resto.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _startTrial,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD166),
                foregroundColor: const Color(0xFF31204F),
                disabledBackgroundColor: Colors.white24,
                disabledForegroundColor: Colors.white60,
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Mulai free trial'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPackageCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pilih durasi Premium',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ..._prices.entries.map((entry) {
            final months = entry.key;
            final selected = _selectedDuration == months;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: selected ? const Color(0xFFF1ECF8) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _selectedDuration = months),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? const Color(0xFF503B78)
                            : Colors.grey.shade300,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          color: selected
                              ? const Color(0xFF503B78)
                              : Colors.grey,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                months == 12 ? '1 tahun' : '$months bulan',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                months == 1
                                    ? 'Harga per bulan'
                                    : '${_formatCurrency((entry.value / months).round())} per bulan',
                                style: const TextStyle(
                                  color: Colors.black54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _formatCurrency(entry.value),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildPaymentCard({
    required String? qrisImageUrl,
    required Map<String, dynamic>? latestRequest,
    required bool hasPendingRequest,
  }) {
    final qrisAvailable = qrisImageUrl != null && qrisImageUrl.isNotEmpty;
    final canSubmit =
        qrisAvailable &&
        _paymentProof != null &&
        !hasPendingRequest &&
        !_isSubmitting;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pembayaran',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (qrisAvailable) ...[
            const Text('Pindai QRIS berikut untuk membayar paket pilihanmu.'),
            const SizedBox(height: 12),
            Center(
              child: Image.network(
                qrisImageUrl,
                height: 220,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const Text(
                  'QRIS tidak dapat dimuat. Hubungi admin.',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Total pembayaran: ${_formatCurrency(_prices[_selectedDuration]!)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (_paymentProof != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  _paymentProof!,
                  height: 160,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            OutlinedButton.icon(
              onPressed: _isSubmitting ? null : _choosePaymentProof,
              icon: const Icon(Icons.upload_file),
              label: Text(
                _paymentProof == null
                    ? 'Pilih bukti pembayaran'
                    : 'Ganti bukti pembayaran',
              ),
            ),
            if (hasPendingRequest)
              _buildRequestStatus(latestRequest)
            else
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: canSubmit ? _submitPaymentProof : null,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Kirim untuk verifikasi'),
                ),
              ),
          ] else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'QRIS pembayaran Premium belum tersedia. Pengajuan paket '
                'berbayar akan dibuka setelah admin mengatur QRIS.',
                style: TextStyle(color: Colors.black87),
              ),
            ),
          if (!hasPendingRequest &&
              latestRequest != null &&
              latestRequest['status'] == 'rejected') ...[
            const SizedBox(height: 12),
            _buildRequestStatus(latestRequest),
          ],
        ],
      ),
    );
  }

  Widget _buildRequestStatus(Map<String, dynamic>? request) {
    if (request == null) return const SizedBox.shrink();
    final status = request['status']?.toString() ?? 'unknown';
    final text = switch (status) {
      'pending_review' => 'Bukti terkirim. Menunggu verifikasi admin.',
      'rejected' => 'Pengajuan sebelumnya ditolak. Kamu dapat mengirim ulang.',
      'approved' => 'Pembayaran sebelumnya telah disetujui.',
      _ => 'Status pengajuan: $status',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        text,
        style: TextStyle(
          color: status == 'rejected' ? Colors.red : Colors.blueGrey,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
