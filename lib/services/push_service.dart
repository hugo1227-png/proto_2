import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'gundua_api_client.dart';
import 'notification_navigation.dart';

/// Native notifications are optional; unconfigured Firebase never blocks login.
class PushService {
  PushService._();
  static final instance = PushService._();
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);
  final _api = GunduaApiClient();
  StreamSubscription<RemoteMessage>? _opened, _foreground;
  StreamSubscription<String>? _refresh;
  int _generation = 0;
  String? _registeredToken;
  static const _tokenStorage = FlutterSecureStorage();
  static const _tokenKey = 'gundua_registered_push_token';
  Future<FirebaseMessaging>? _initializing;
  Future<FirebaseMessaging> _messaging() => _initializing ??= _initialize();
  Future<FirebaseMessaging> _initialize() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    return FirebaseMessaging.instance;
  }

  Future<void> start(BuildContext context) async {
    if (!supported || !await _api.hasSession || !context.mounted) return;
    final generation = ++_generation;
    await _opened?.cancel();
    await _foreground?.cancel();
    await _refresh?.cancel();
    try {
      final messaging = await _messaging();
      if (generation != _generation || !context.mounted) return;
      _opened = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        if (context.mounted && generation == _generation) {
          unawaited(_open(context, message));
        }
      });
      _foreground = FirebaseMessaging.onMessage.listen((message) {
        if (!context.mounted || generation != _generation) return;
        final id = message.data['notificationId'];
        if (id is! String) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              message.notification?.body ?? 'Tens uma nova notificação.',
            ),
            action: SnackBarAction(
              label: 'Abrir',
              onPressed: () => unawaited(_open(context, message)),
            ),
          ),
        );
      });
      _refresh = messaging.onTokenRefresh.listen((token) {
        if (generation == _generation) {
          unawaited(_registerSafely(token, generation));
        }
      });
      final initial = await messaging.getInitialMessage();
      if (initial != null && context.mounted && generation == _generation) {
        unawaited(_open(context, initial));
      }
      await sync();
    } catch (_) {
      _initializing =
          null; /* Firebase credentials are optional until configured. */
    }
  }

  Future<void> _open(BuildContext context, RemoteMessage message) async {
    final id = message.data['notificationId'];
    if (id is String && context.mounted) await openNotificationId(context, id);
  }

  Future<void> _registerSafely(String token, int generation) async {
    try {
      final settings = await (await _messaging()).getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await _register(token, generation);
      } else {
        await _unregister(generation);
      }
    } catch (_) {
      /* retry on resume */
    }
  }

  Future<void> _register(String token, int generation) async {
    if (generation != _generation ||
        !await _api.hasSession ||
        generation != _generation) {
      return;
    }
    final previous =
        _registeredToken ?? await _tokenStorage.read(key: _tokenKey);
    if (generation != _generation) return;
    await _api.put('/me/push/device', {
      'token': token,
      'platform': defaultTargetPlatform == TargetPlatform.iOS
          ? 'ios'
          : 'android',
      'previousToken': previous,
    });
    if (generation == _generation) {
      _registeredToken = token;
      await _tokenStorage.write(key: _tokenKey, value: token);
    }
  }

  Future<void> _unregister(int generation) async {
    if (generation != _generation) return;
    final messaging = await _messaging();
    final token = _registeredToken ?? await _tokenStorage.read(key: _tokenKey);
    if (generation != _generation) return;
    if (token == null) return;
    try {
      await _api.delete('/me/push/device', {'token': token});
    } finally {
      if (generation == _generation) {
        await messaging.deleteToken();
        _registeredToken = null;
        await _tokenStorage.delete(key: _tokenKey);
      }
    }
  }

  Future<bool> sync({bool requestPermission = false}) async {
    if (!supported || !await _api.hasSession) return false;
    final generation = _generation;
    final messaging = await _messaging();
    final settings = requestPermission
        ? await messaging.requestPermission()
        : await messaging.getNotificationSettings();
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional) {
      await _unregister(generation);
      return false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      for (var i = 0; i < 8; i++) {
        if (await messaging.getAPNSToken() != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      if (await messaging.getAPNSToken() == null) return false;
    }
    final token = await messaging.getToken();
    if (token == null || generation != _generation) return false;
    await _register(token, generation);
    return true;
  }

  Future<void> stop() async {
    ++_generation;
    _registeredToken = null;
    await _opened?.cancel();
    await _foreground?.cancel();
    await _refresh?.cancel();
    _opened = null;
    _foreground = null;
    _refresh = null;
  }
}
