import 'dart:io';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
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
  static const Map<int, int> _prices = PremiumService.packagePrices;
  final PremiumService _premiumService = PremiumService();
  final ImagePicker _imagePicker = ImagePicker();
  Map<String, dynamic>? _premiumData;
  File? _paymentProof;
  int _selectedDuration = 1;
  String? _selectedPaymentMethod;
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
        final availableMethods = _availablePaymentMethods(data);
        if (!availableMethods.contains(_selectedPaymentMethod)) {
          _selectedPaymentMethod = availableMethods.isEmpty
              ? null
              : availableMethods.first;
        }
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

  List<String> _availablePaymentMethods(Map<String, dynamic> settings) {
    final methods = <String>[];
    if (_hasText(settings['qrisImageUrl'])) methods.add('qris');
    if (_hasCompletePaymentDetails(settings, [
      'bankName',
      'bankAccountNumber',
      'bankAccountHolder',
    ])) {
      methods.add('bank_transfer');
    }
    if (_hasCompletePaymentDetails(settings, [
      'eWalletName',
      'eWalletNumber',
      'eWalletAccountHolder',
    ])) {
      methods.add('e_wallet');
    }
    return methods;
  }

  bool _hasCompletePaymentDetails(
    Map<String, dynamic> settings,
    List<String> keys,
  ) {
    return keys.every((key) => _hasText(settings[key]));
  }

  bool _hasText(dynamic value) => value is String && value.trim().isNotEmpty;

  String _friendlyError(Object error, {bool loading = false}) {
    if (error is FirebaseException) {
      if (error.code == 'permission-denied') {
        return 'Akun ini tidak memiliki izin untuk mengakses layanan Premium.';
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

  Future<void> _confirmCancelPremium() async {
    if (_isSubmitting) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan Premium?'),
        content: const Text(
          'Premium akan langsung berhenti aktif dan sisa masa aktif tidak dapat dikembalikan. Anda dapat memilih paket baru setelah pembatalan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Batalkan Premium'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      await _premiumService.cancelPremium(widget.restaurant.id);
      if (!mounted) return;
      setState(() => _paymentProof = null);
      await _loadPremiumData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Premium berhasil dibatalkan.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pembatalan Premium gagal: ${_friendlyError(error)}'),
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
        paymentMethod: _selectedPaymentMethod!,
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
                padding: const EdgeInsets.all(14),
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
                    _buildActiveCard(
                      boostUntil,
                      onCancel: _confirmCancelPremium,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (!trialUsed && !isPremiumActive) ...[
                    _buildTrialCard(),
                    const SizedBox(height: 16),
                  ],
                  if (!isPremiumActive) ...[
                    _buildPackageCard(),
                    const SizedBox(height: 16),
                    _buildPaymentCard(
                      paymentSettings: premiumData ?? const {},
                      selectedPaymentMethod: _selectedPaymentMethod,
                      onPaymentMethodSelected: (method) {
                        setState(() => _selectedPaymentMethod = method);
                      },
                      latestRequest: latestRequest,
                      hasPendingRequest: hasPendingRequest,
                    ),
                  ],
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

  Widget _buildActiveCard(
    DateTime boostUntil, {
    required VoidCallback onCancel,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.workspace_premium,
                color: Colors.green.shade700,
                size: 30,
              ),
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
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isSubmitting ? null : onCancel,
              icon: const Icon(Icons.cancel_outlined),
              label: const Text('Batalkan Premium'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade700,
                side: BorderSide(color: Colors.red.shade300),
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
    required Map<String, dynamic> paymentSettings,
    required String? selectedPaymentMethod,
    required ValueChanged<String> onPaymentMethodSelected,
    required Map<String, dynamic>? latestRequest,
    required bool hasPendingRequest,
  }) {
    final qrisImageUrl = paymentSettings['qrisImageUrl'] as String?;
    final qrisAvailable = _hasText(qrisImageUrl);
    final bankAvailable = _hasCompletePaymentDetails(paymentSettings, [
      'bankName',
      'bankAccountNumber',
      'bankAccountHolder',
    ]);
    final eWalletAvailable = _hasCompletePaymentDetails(paymentSettings, [
      'eWalletName',
      'eWalletNumber',
      'eWalletAccountHolder',
    ]);
    final paymentMethods = _availablePaymentMethods(paymentSettings);
    final activePaymentMethod = paymentMethods.contains(selectedPaymentMethod)
        ? selectedPaymentMethod
        : paymentMethods.isEmpty
        ? null
        : paymentMethods.first;
    final canSubmit =
        paymentMethods.contains(selectedPaymentMethod) &&
        _paymentProof != null &&
        !hasPendingRequest &&
        !_isSubmitting;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pembayaran',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          if (!qrisAvailable && !bankAvailable && !eWalletAvailable)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Metode pembayaran Premium belum tersedia. Silakan hubungi admin.',
                style: TextStyle(color: Colors.black87),
              ),
            )
          else ...[
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Metode pembayaran',
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: activePaymentMethod,
                  isExpanded: true,
                  isDense: true,
                  itemHeight: 50,
                  menuMaxHeight: 180,
                  borderRadius: BorderRadius.circular(12),
                  dropdownColor: Colors.white,
                  items: paymentMethods
                      .map(
                        (method) => DropdownMenuItem(
                          value: method,
                          child: Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: Colors.deepPurple.shade50,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  _paymentMethodIcon(method),
                                  color: Colors.deepPurple.shade700,
                                  size: 17,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _paymentMethodLabel(method, paymentSettings),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _isSubmitting
                      ? null
                      : (method) {
                          if (method != null) {
                            onPaymentMethodSelected(method);
                          }
                        },
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildSelectedPaymentDetails(paymentSettings, activePaymentMethod),
            const SizedBox(height: 10),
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
            const SizedBox(height: 4),
            const Text(
              'Unggah bukti pembayaran setelah transfer selesai.',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            OutlinedButton.icon(
              onPressed: _isSubmitting ? null : _choosePaymentProof,
              icon: const Icon(Icons.upload_file),
              label: Text(
                _paymentProof == null
                    ? 'Unggah bukti pembayaran'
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
          ],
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

  String _paymentMethodLabel(
    String method,
    Map<String, dynamic> paymentSettings,
  ) {
    return switch (method) {
      'qris' => 'QRIS',
      'bank_transfer' => 'Transfer Bank - ${paymentSettings['bankName']}',
      'e_wallet' => 'E-Wallet - ${paymentSettings['eWalletName']}',
      _ => method,
    };
  }

  IconData _paymentMethodIcon(String method) {
    return switch (method) {
      'qris' => Icons.qr_code_2,
      'bank_transfer' => Icons.account_balance,
      'e_wallet' => Icons.account_balance_wallet_outlined,
      _ => Icons.payments_outlined,
    };
  }

  Widget _buildSelectedPaymentDetails(
    Map<String, dynamic> paymentSettings,
    String? method,
  ) {
    return switch (method) {
      'qris' => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pindai QRIS admin untuk membayar.',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Center(
            child: Image.network(
              paymentSettings['qrisImageUrl'] as String,
              height: 180,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Text(
                'QRIS tidak dapat dimuat. Hubungi admin.',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ),
        ],
      ),
      'bank_transfer' => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Transfer ke rekening admin berikut:',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
          const SizedBox(height: 6),
          _buildReadOnlyPaymentField(
            'Bank',
            paymentSettings['bankName'] as String,
          ),
          _buildReadOnlyPaymentField(
            'Nomor rekening',
            paymentSettings['bankAccountNumber'] as String,
          ),
          _buildReadOnlyPaymentField(
            'Nama pemilik rekening',
            paymentSettings['bankAccountHolder'] as String,
          ),
        ],
      ),
      'e_wallet' => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Kirim pembayaran ke akun e-wallet admin berikut:',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
          const SizedBox(height: 6),
          _buildReadOnlyPaymentField(
            'E-wallet',
            paymentSettings['eWalletName'] as String,
          ),
          _buildReadOnlyPaymentField(
            'Nomor e-wallet',
            paymentSettings['eWalletNumber'] as String,
          ),
          _buildReadOnlyPaymentField(
            'Nama pemilik e-wallet',
            paymentSettings['eWalletAccountHolder'] as String,
          ),
        ],
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _buildReadOnlyPaymentField(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(color: Colors.grey.shade700, fontSize: 11),
            ),
            const SizedBox(height: 2),
            SelectableText(
              value,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRequestStatus(Map<String, dynamic>? request) {
    if (request == null) return const SizedBox.shrink();
    final status = request['status']?.toString() ?? 'unknown';
    final rejectionReason = request['rejectionReason']?.toString().trim();
    final text = switch (status) {
      'pending_review' => 'Bukti terkirim. Menunggu verifikasi admin.',
      'rejected' => 'Pengajuan sebelumnya ditolak. Kamu dapat mengirim ulang.',
      'approved' => 'Pembayaran sebelumnya telah disetujui.',
      _ => 'Status pengajuan: $status',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: TextStyle(
              color: status == 'rejected' ? Colors.red : Colors.blueGrey,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (status == 'rejected' &&
              rejectionReason != null &&
              rejectionReason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Alasan admin: $rejectionReason',
              style: const TextStyle(color: Colors.black87),
            ),
          ],
        ],
      ),
    );
  }
}
