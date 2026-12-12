import 'dart:async';

import 'package:flutter/material.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';

import 'no_internet_screen.dart';

class InternetConnectionGate extends StatefulWidget {
  const InternetConnectionGate({
    super.key,
    required this.child,
    this.connection,
  });

  final Widget child;
  final InternetConnection? connection;

  @override
  State<InternetConnectionGate> createState() => _InternetConnectionGateState();
}

class _InternetConnectionGateState extends State<InternetConnectionGate> {
  StreamSubscription<InternetStatus>? _subscription;
  bool _hasReceivedStatus = false;
  bool _hasInternet = false;
  bool _hasOpenedApp = false;
  bool _isRetrying = false;

  InternetConnection get _connection =>
      widget.connection ?? InternetConnection();

  @override
  void initState() {
    super.initState();
    _subscription = _connection.onStatusChange.listen(_handleStatusChange);
    _connection.setIntervalAndResetTimer(const Duration(seconds: 5));
  }

  void _handleStatusChange(InternetStatus status) {
    if (!mounted) return;

    setState(() {
      _hasReceivedStatus = true;
      _hasInternet = status == InternetStatus.connected;
      _hasOpenedApp = _hasOpenedApp || _hasInternet;
      _isRetrying = false;
    });
  }

  Future<void> _retryConnection() async {
    if (_isRetrying) return;
    setState(() => _isRetrying = true);

    final hasInternet = await _connection.hasInternetAccess;
    if (!mounted) return;

    setState(() {
      _hasReceivedStatus = true;
      _hasInternet = hasInternet;
      _hasOpenedApp = _hasOpenedApp || hasInternet;
      _isRetrying = false;
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasReceivedStatus) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!_hasOpenedApp) {
      return NoInternetScreen(
        onRetry: _retryConnection,
        isChecking: _isRetrying,
      );
    }

    return Stack(
      children: [
        widget.child,
        if (!_hasInternet)
          Positioned.fill(
            child: NoInternetScreen(
              onRetry: _retryConnection,
              isChecking: _isRetrying,
            ),
          ),
      ],
    );
  }
}
