import 'dart:async';

import 'package:flutter/material.dart';

class PremiumBadge extends StatefulWidget {
  final DateTime? boostUntil;

  const PremiumBadge({super.key, required this.boostUntil});

  @override
  State<PremiumBadge> createState() => _PremiumBadgeState();
}

class _PremiumBadgeState extends State<PremiumBadge> {
  Timer? _expiryTimer;

  bool get _isActive => widget.boostUntil?.isAfter(DateTime.now()) ?? false;

  @override
  void initState() {
    super.initState();
    _scheduleExpiryUpdate();
  }

  @override
  void didUpdateWidget(covariant PremiumBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.boostUntil != widget.boostUntil) {
      _scheduleExpiryUpdate();
    }
  }

  void _scheduleExpiryUpdate() {
    _expiryTimer?.cancel();
    final boostUntil = widget.boostUntil;
    if (boostUntil == null || !boostUntil.isAfter(DateTime.now())) return;

    _expiryTimer = Timer(boostUntil.difference(DateTime.now()), () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isActive) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFEDE7F6),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFFD1C4E9)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.workspace_premium_outlined,
            color: Color(0xFF673AB7),
            size: 13,
          ),
          SizedBox(width: 4),
          Text(
            'Premium',
            style: TextStyle(
              color: Color(0xFF673AB7),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
