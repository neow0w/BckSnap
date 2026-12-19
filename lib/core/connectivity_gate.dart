import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import 'app_toast.dart';
import 'theme.dart';

/// Shows a pop-up on top of every screen when the device has no internet
/// (wifi or mobile data is off). It closes by itself once the connection
/// comes back, and the person can also dismiss it and keep going.
///
/// Wrap the app once, in the MaterialApp builder (see main.dart).
class ConnectivityGate extends StatefulWidget {
  final Widget child;
  const ConnectivityGate({super.key, required this.child});

  @override
  State<ConnectivityGate> createState() => _ConnectivityGateState();
}

class _ConnectivityGateState extends State<ConnectivityGate> {
  final _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _sub;

  bool _offline = false;
  bool _dismissed = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _check(initial: true);
    _sub = _connectivity.onConnectivityChanged.listen(_apply);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _check({bool initial = false}) async {
    if (mounted) setState(() => _checking = true);
    try {
      _apply(await _connectivity.checkConnectivity(), initial: initial);
    } catch (_) {
      // If the check itself fails, do not bother the person.
    }
    if (mounted) setState(() => _checking = false);
  }

  void _apply(List<ConnectivityResult> results, {bool initial = false}) {
    final offline =
        results.isEmpty || results.every((r) => r == ConnectivityResult.none);
    if (!mounted || offline == _offline) return;
    setState(() {
      _offline = offline;
      // Show the pop-up again the next time the connection drops.
      if (!offline) _dismissed = false;
    });
    if (!offline && !initial) AppToast.success('Back online');
  }

  @override
  Widget build(BuildContext context) {
    final show = _offline && !_dismissed;
    return Stack(
      children: [
        widget.child,
        if (show)
          Positioned.fill(
            child: Material(
              color: Colors.black54,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: _card(context),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _card(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 48,
            color: AppColors.primary,
          ),
          const SizedBox(height: 16),
          Text(
            'No internet connection',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Please turn on your Wi-Fi or mobile data before using BckSnap.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _checking ? null : _check,
              child: Text(_checking ? 'Checking...' : 'Try again'),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => _dismissed = true),
            child: const Text('Dismiss'),
          ),
        ],
      ),
    );
  }
}
