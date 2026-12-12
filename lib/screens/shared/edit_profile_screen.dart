// screens/shared/edit_profile_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../../providers/auth_provider.dart';
import '../../models/user_model.dart';
import '../../services/cloudinary_service.dart';
import '../../services/premium_service.dart';
import '../../utils/theme.dart';
import '../../widgets/PhoneNumberInput.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _bankAccountNumberController = TextEditingController();
  final _bankAccountHolderController = TextEditingController();
  final _eWalletNameController = TextEditingController();
  final _eWalletNumberController = TextEditingController();
  final _eWalletAccountHolderController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  bool _isLoading = false;
  bool _isInitialized = false;
  bool _isUploadingImage = false;
  bool _isLoadingQris = false;
  bool _isUploadingQris = false;
  bool _isSavingPaymentDetails = false;
  String _selectedAdminPaymentMethod = 'bank_transfer';
  String? _newProfileImageUrl;
  String? _premiumQrisImageUrl;
  String? _qrisError;
  String? _paymentDetailsError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      _loadUserData();
      if (context.read<AuthProvider>().user?.role == 'Admin') {
        _loadAdminPaymentSettings();
      }
      _isInitialized = true;
    }
  }

  Future<void> _loadAdminPaymentSettings() async {
    setState(() {
      _isLoadingQris = true;
      _qrisError = null;
    });
    try {
      final settings = await PremiumService().getAdminPaymentSettings();
      if (!mounted) return;
      setState(() {
        _premiumQrisImageUrl = settings['qrisImageUrl'];
        _bankNameController.text = settings['bankName'] ?? '';
        _bankAccountNumberController.text = settings['bankAccountNumber'] ?? '';
        _bankAccountHolderController.text = settings['bankAccountHolder'] ?? '';
        _eWalletNameController.text = settings['eWalletName'] ?? '';
        _eWalletNumberController.text = settings['eWalletNumber'] ?? '';
        _eWalletAccountHolderController.text =
            settings['eWalletAccountHolder'] ?? '';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _qrisError = error.toString());
    } finally {
      if (mounted) setState(() => _isLoadingQris = false);
    }
  }

  void _loadUserData() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;

    if (user != null) {
      _usernameController.text = user.username;
      _emailController.text = user.email;
      _phoneController.text = user.phone ?? '';
      _addressController.text = user.address ?? '';
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _bankNameController.dispose();
    _bankAccountNumberController.dispose();
    _bankAccountHolderController.dispose();
    _eWalletNameController.dispose();
    _eWalletNumberController.dispose();
    _eWalletAccountHolderController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;

      if (user == null) {
        throw Exception('User not found');
      }

      final newEmail = _emailController.text.trim();
      final emailChanged = user.email != newEmail;

      // Jika email berubah, JANGAN IZINKAN karena akan menyebabkan masalah login
      if (emailChanged) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Maaf, email tidak bisa diubah. Silakan hubungi admin jika perlu mengubah email.',
            ),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 4),
          ),
        );
        setState(() {
          _isLoading = false;
        });
        return;
      }

      // Update data di Firestore
      final Map<String, dynamic> updateData = {
        'username': _usernameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'address': _addressController.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // Tambahkan profileImage jika ada yang baru
      if (_newProfileImageUrl != null) {
        updateData['profileImage'] = _newProfileImageUrl!;
      }

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.id)
          .update(updateData);

      // Update user di AuthProvider
      await authProvider.refreshUser();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil berhasil diperbarui'),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      print('Error saving profile: $e');
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memperbarui profil: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveAdminPaymentDetails() async {
    if (_isSavingPaymentDetails) return;
    setState(() {
      _isSavingPaymentDetails = true;
      _paymentDetailsError = null;
    });

    try {
      final premiumService = PremiumService();
      if (_selectedAdminPaymentMethod == 'bank_transfer') {
        await premiumService.setBankTransferDetails(
          bankName: _bankNameController.text,
          bankAccountNumber: _bankAccountNumberController.text,
          bankAccountHolder: _bankAccountHolderController.text,
        );
      } else if (_selectedAdminPaymentMethod == 'e_wallet') {
        await premiumService.setEWalletDetails(
          eWalletName: _eWalletNameController.text,
          eWalletNumber: _eWalletNumberController.text,
          eWalletAccountHolder: _eWalletAccountHolderController.text,
        );
      } else {
        throw StateError('Pilih Transfer Bank atau E-wallet untuk menyimpan.');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Detail pembayaran Premium berhasil disimpan.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst(
        RegExp(r'^(Bad state|Invalid argument): '),
        '',
      );
      setState(() => _paymentDetailsError = message);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan detail pembayaran: $message'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSavingPaymentDetails = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.user;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Edit Profile'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: user == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Profile Picture
                    Center(child: _buildProfilePicture(user)),
                    const SizedBox(height: 24),

                    // Role Badge
                    _buildRoleBadge(user),
                    const SizedBox(height: 24),

                    // Section Title
                    const Text(
                      'Informasi Akun',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Username Field
                    _buildTextField(
                      controller: _usernameController,
                      label: 'Username',
                      icon: Icons.person,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Username tidak boleh kosong';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Email Field (Read-only)
                    _buildTextField(
                      controller: _emailController,
                      label: 'Email',
                      icon: Icons.email,
                      keyboardType: TextInputType.emailAddress,
                      enabled: false,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Email tidak boleh kosong';
                        }
                        if (!value.contains('@')) {
                          return 'Email tidak valid';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: Text(
                        'Email tidak dapat diubah',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Phone Field dengan label
                    const Text(
                      'Nomor Telepon',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    PhoneNumberInput(
                      onChanged: (value) {
                        _phoneController.text = value;
                      },
                      initialPhoneNumber: _phoneController.text,
                    ),
                    const SizedBox(height: 16),

                    // Conditional fields berdasarkan role
                    if (user.role == 'Pengguna' ||
                        user.role == 'Pemilik Resto') ...[
                      _buildTextField(
                        controller: _addressController,
                        label: 'Alamat',
                        icon: Icons.location_on,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Info tambahan untuk Admin
                    if (user.role == 'Admin') ...[
                      _buildAdminPaymentDetails(),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue[50],
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.blue[100]!),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: Colors.blue[700],
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Akun Admin memiliki akses penuh ke sistem',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.blue[800],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Info tambahan untuk Pemilik Resto
                    if (user.role == 'Pemilik Resto') ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green[50],
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.green[100]!),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.restaurant,
                              size: 16,
                              color: Colors.green[700],
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Kelola restoran dan terima reservasi pelanggan',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.green[800],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Info tambahan untuk Pengguna
                    if (user.role == 'Pengguna') ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.orange[50],
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.orange[100]!),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.person,
                              size: 16,
                              color: Colors.orange[700],
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Cari dan reservasi restoran favoritmu',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.orange[800],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    const SizedBox(height: 16),

                    // Save Button
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _saveProfile,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryOrange,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                          elevation: 0,
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Simpan Perubahan',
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
            ),
    );
  }

  Widget _buildProfilePicture(UserModel user) {
    final profileImageUrl = _newProfileImageUrl ?? user.profileImage;

    return Stack(
      children: [
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            color: AppColors.lightOrange,
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.primaryOrange.withValues(alpha: 0.3),
              width: 2,
            ),
          ),
          child: ClipOval(
            child: _isUploadingImage
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primaryOrange,
                      strokeWidth: 2,
                    ),
                  )
                : profileImageUrl != null && profileImageUrl.isNotEmpty
                ? Image.network(
                    profileImageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Icon(
                        Icons.person,
                        size: 60,
                        color: AppColors.primaryOrange,
                      );
                    },
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Center(
                        child: CircularProgressIndicator(
                          value: loadingProgress.expectedTotalBytes != null
                              ? loadingProgress.cumulativeBytesLoaded /
                                    loadingProgress.expectedTotalBytes!
                              : null,
                          color: AppColors.primaryOrange,
                          strokeWidth: 2,
                        ),
                      );
                    },
                  )
                : Icon(Icons.person, size: 60, color: AppColors.primaryOrange),
          ),
        ),
        Positioned(
          bottom: 0,
          right: 0,
          child: GestureDetector(
            onTap: _isUploadingImage ? null : _pickAndUploadProfileImage,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.primaryOrange,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(
                Icons.camera_alt,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAdminPaymentDetails() {
    return Card(
      color: Colors.grey[50],
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Metode pembayaran Premium',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Pilih metode yang ingin diatur. Metode dengan detail lengkap akan tersedia bagi pemilik resto.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 8),
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Pilih metode',
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedAdminPaymentMethod,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: 'bank_transfer',
                      child: Text('Transfer Bank'),
                    ),
                    DropdownMenuItem(
                      value: 'e_wallet',
                      child: Text('E-Wallet'),
                    ),
                    DropdownMenuItem(value: 'qris', child: Text('QRIS')),
                  ],
                  onChanged:
                      _isLoadingQris ||
                          _isSavingPaymentDetails ||
                          _isUploadingQris
                      ? null
                      : (method) {
                          if (method == null) return;
                          setState(() {
                            _selectedAdminPaymentMethod = method;
                            _paymentDetailsError = null;
                          });
                        },
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_isLoadingQris)
              const Center(child: CircularProgressIndicator())
            else if (_qrisError != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Gagal memuat pengaturan pembayaran: $_qrisError',
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Coba lagi',
                    onPressed: _isUploadingQris
                        ? null
                        : _loadAdminPaymentSettings,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              )
            else if (_selectedAdminPaymentMethod == 'bank_transfer') ...[
              _buildTextField(
                controller: _bankNameController,
                label: 'Nama bank',
                icon: Icons.account_balance,
                compact: true,
              ),
              const SizedBox(height: 8),
              _buildTextField(
                controller: _bankAccountNumberController,
                label: 'Nomor rekening',
                icon: Icons.numbers,
                keyboardType: TextInputType.number,
                compact: true,
              ),
              const SizedBox(height: 8),
              _buildTextField(
                controller: _bankAccountHolderController,
                label: 'Nama pemilik rekening',
                icon: Icons.person_outline,
                compact: true,
              ),
              _buildPaymentDetailsSaveButton('Simpan rekening bank'),
            ] else if (_selectedAdminPaymentMethod == 'e_wallet') ...[
              _buildTextField(
                controller: _eWalletNameController,
                label: 'Nama e-wallet',
                icon: Icons.account_balance_wallet_outlined,
                compact: true,
              ),
              const SizedBox(height: 8),
              _buildTextField(
                controller: _eWalletNumberController,
                label: 'Nomor e-wallet',
                icon: Icons.phone_android,
                keyboardType: TextInputType.phone,
                compact: true,
              ),
              const SizedBox(height: 8),
              _buildTextField(
                controller: _eWalletAccountHolderController,
                label: 'Nama pemilik e-wallet',
                icon: Icons.person_outline,
                compact: true,
              ),
              _buildPaymentDetailsSaveButton('Simpan e-wallet'),
            ] else
              _buildAdminQrisSettings(),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentDetailsSaveButton(String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_paymentDetailsError != null) ...[
          const SizedBox(height: 8),
          Text(
            _paymentDetailsError!,
            style: const TextStyle(color: Colors.red),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
            onPressed: _isSavingPaymentDetails
                ? null
                : _saveAdminPaymentDetails,
            icon: _isSavingPaymentDetails
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(label),
          ),
        ),
      ],
    );
  }

  Widget _buildAdminQrisSettings() {
    final qrisImageUrl = _premiumQrisImageUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'QRIS ini akan ditampilkan kepada pemilik resto.',
          style: TextStyle(color: Colors.black54),
        ),
        const SizedBox(height: 8),
        if (qrisImageUrl != null && qrisImageUrl.isNotEmpty)
          Center(
            child: Image.network(
              qrisImageUrl,
              height: 160,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Text(
                'Gambar QRIS tidak dapat ditampilkan.',
                style: TextStyle(color: Colors.red),
              ),
            ),
          )
        else
          const Text(
            'QRIS belum diunggah.',
            style: TextStyle(color: Colors.black54),
          ),
        const SizedBox(height: 12),
        Center(
          child: OutlinedButton.icon(
            onPressed: _isUploadingQris ? null : _pickAndUploadQris,
            icon: _isUploadingQris
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.qr_code),
            label: Text(
              qrisImageUrl == null || qrisImageUrl.isEmpty
                  ? 'Unggah QRIS'
                  : 'Ganti QRIS',
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickAndUploadQris() async {
    final pickedImage = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 90,
    );
    if (pickedImage == null || !mounted) return;

    final shouldUpload = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pratinjau QRIS'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Pastikan gambar QRIS sudah benar sebelum diunggah.'),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: Image.file(
                File(pickedImage.path),
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) =>
                    const Text('Pratinjau gambar tidak dapat ditampilkan.'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unggah QRIS'),
          ),
        ],
      ),
    );
    if (shouldUpload != true || !mounted) return;

    setState(() {
      _isUploadingQris = true;
      _qrisError = null;
    });
    try {
      final imageUrl = await CloudinaryService.uploadImage(
        File(pickedImage.path),
        folder: 'premium_payment_settings',
      );
      if (imageUrl == null) {
        throw Exception('QRIS gagal diunggah.');
      }
      await PremiumService().setQris(imageUrl);
      if (!mounted) return;
      setState(() => _premiumQrisImageUrl = imageUrl);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('QRIS pembayaran Premium berhasil diperbarui.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _qrisError = error.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengatur QRIS: $error'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUploadingQris = false);
    }
  }

  Future<void> _pickAndUploadProfileImage() async {
    // Show dialog untuk pilih sumber gambar
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Pilih Sumber Foto',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(
                    Icons.photo_library,
                    color: AppColors.primaryOrange,
                  ),
                  title: const Text('Galeri'),
                  onTap: () => Navigator.pop(context, ImageSource.gallery),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.camera_alt,
                    color: AppColors.primaryOrange,
                  ),
                  title: const Text('Kamera'),
                  onTap: () => Navigator.pop(context, ImageSource.camera),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Batal',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source == null) return;

    try {
      // Pick image
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 512,
        maxHeight: 512,
      );

      if (pickedFile == null) return;

      setState(() {
        _isUploadingImage = true;
      });

      // Upload to Cloudinary
      final imageFile = File(pickedFile.path);
      final uploadedUrl = await CloudinaryService.uploadImage(
        imageFile,
        folder: 'profile_pictures',
      );

      if (uploadedUrl != null) {
        setState(() {
          _newProfileImageUrl = uploadedUrl;
          _isUploadingImage = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Foto profil berhasil diupload'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        setState(() {
          _isUploadingImage = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal upload foto profil'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isUploadingImage = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    int maxLines = 1,
    bool enabled = true,
    String? Function(String?)? validator,
    bool compact = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: compact ? 13 : 14,
          ),
        ),
        SizedBox(height: compact ? 5 : 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: enabled ? AppColors.primaryOrange : Colors.grey[300]!,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(30),
            color: enabled ? Colors.white : Colors.grey[100],
          ),
          child: TextFormField(
            controller: controller,
            keyboardType: keyboardType,
            maxLines: maxLines,
            enabled: enabled,
            validator: validator,
            decoration: InputDecoration(
              isDense: compact,
              hintText: enabled ? 'Isikan $label' : label,
              hintStyle: TextStyle(
                color: enabled ? Colors.grey : Colors.grey[500],
              ),
              prefixIcon: Icon(
                icon,
                color: enabled ? AppColors.primaryOrange : Colors.grey[400],
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: compact ? 10 : 16,
              ),
            ),
            style: TextStyle(color: enabled ? Colors.black : Colors.grey[600]),
          ),
        ),
      ],
    );
  }

  Widget _buildRoleBadge(UserModel user) {
    Color roleColor;
    switch (user.role) {
      case 'Admin':
        roleColor = Colors.red;
        break;
      case 'Pemilik Resto':
        roleColor = Colors.blue;
        break;
      case 'Pengguna':
        roleColor = Colors.green;
        break;
      default:
        roleColor = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: roleColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: roleColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_user, color: roleColor),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Role Akun',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              Text(
                user.displayRole,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: roleColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
