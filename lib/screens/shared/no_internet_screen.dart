import 'package:flutter/material.dart';

import '../../utils/theme.dart';

class NoInternetScreen extends StatelessWidget {
  const NoInternetScreen({
    super.key,
    required this.onRetry,
    this.isChecking = false,
  });

  final VoidCallback onRetry;
  final bool isChecking;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 88,
                  color: AppColors.primaryOrange,
                ),
                const SizedBox(height: 24),
                const Text(
                  'Tidak ada koneksi internet',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  'Periksa koneksi internet Anda, lalu coba lagi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 28),
                ElevatedButton.icon(
                  onPressed: isChecking ? null : onRetry,
                  icon: isChecking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  label: Text(isChecking ? 'Memeriksa koneksi...' : 'Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
