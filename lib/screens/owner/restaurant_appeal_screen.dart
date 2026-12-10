import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/restaurant_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/restaurant_provider.dart';
import '../../utils/theme.dart';

class RestaurantAppealScreen extends StatefulWidget {
  final Restaurant restaurant;

  const RestaurantAppealScreen({super.key, required this.restaurant});

  @override
  State<RestaurantAppealScreen> createState() =>
      _RestaurantAppealScreenState();
}

class _RestaurantAppealScreenState extends State<RestaurantAppealScreen> {
  final _formKey = GlobalKey<FormState>();
  final _messageController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submitAppeal() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;
    final userId = context.read<AuthProvider>().user?.id;
    if (userId == null) {
      _showMessage('Sesi Anda berakhir. Silakan login kembali.');
      return;
    }

    setState(() => _isSubmitting = true);
    final submitted = await context
        .read<RestaurantProvider>()
        .submitRestaurantAppeal(
          restaurantId: widget.restaurant.id,
          ownerId: userId,
          restaurantName: widget.restaurant.name,
          message: _messageController.text.trim(),
        );
    if (!mounted) return;

    setState(() => _isSubmitting = false);
    if (submitted) {
      Navigator.pop(context, true);
      return;
    }
    _showMessage(
      'Banding belum dapat dikirim. Periksa koneksi dan coba lagi.',
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Ajukan Banding'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                widget.restaurant.name,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Jelaskan mengapa Anda merasa keputusan penolakan perlu ditinjau kembali. '
                'Sertakan informasi yang membantu admin memverifikasi lokasi atau data restoran.',
                style: TextStyle(color: Colors.black87, height: 1.45),
              ),
              if (widget.restaurant.rejectionReason != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Text(
                    'Alasan admin: ${widget.restaurant.rejectionReason}',
                    style: const TextStyle(height: 1.4),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              TextFormField(
                controller: _messageController,
                maxLines: 6,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Sanggahan Anda',
                  hintText: 'Tuliskan keterangan atau bukti pendukung...',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                  filled: true,
                  fillColor: Colors.white,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Sanggahan perlu diisi.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _submitAppeal,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Kirim Banding'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
