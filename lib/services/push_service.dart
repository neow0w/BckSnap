import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

import '../config/backend_config.dart';
import '../core/app_toast.dart';
import 'auth_service.dart';

// TODO: migrate off getToken()/onTokenRefresh to register()/onRegistered once
// the backend can send to Firebase Installation IDs. onRegistered returns an
// Installation ID, not an FCM token, so the Worker's /api/push/* endpoints and
// sendFcmMessage must change first.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  bool _listening = false;
  String? _registeredToken;

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> sync() async {
    if (!_supported) return;
    try {
      final auth = AuthService();
      if (auth.accountUser == null || auth.isStaffAccount) return;

      if (!await Permission.notification.isGranted) {
        await unregister();
        return;
      }

      final messaging = FirebaseMessaging.instance;
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token == null) return;

      if (token != _registeredToken) {
        await _post('/api/push/register', {
          'token': token,
          'platform': defaultTargetPlatform == TargetPlatform.iOS
              ? 'ios'
              : 'android',
        });
        _registeredToken = token;
      }

      if (!_listening) {
        _listening = true;
        // ignore: deprecated_member_use
        messaging.onTokenRefresh.listen((_) {
          _registeredToken = null;
          sync();
        });
        FirebaseMessaging.onMessage.listen((message) {
          final n = message.notification;
          if (n == null) return;
          AppToast.info(n.title ?? 'BckSnap', n.body);
        });
      }
    } catch (e) {
      debugPrint('[PUSH] sync failed: $e');
    }
  }

  Future<void> unregister() async {
    if (!_supported) return;
    try {
      final token =
          _registeredToken ??
          // ignore: deprecated_member_use
          await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await _post('/api/push/unregister', {'token': token});
      _registeredToken = null;
    } catch (e) {
      debugPrint('[PUSH] unregister failed: $e');
    }
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    final idToken = await AuthService().getFirebaseIdToken();
    final response = await http
        .post(
          Uri.parse('${BackendConfig.baseUrl}$path'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('HTTP ${response.statusCode}: ${response.body}');
    }
  }
}
