import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'session_http.dart' if (dart.library.js_interop) 'session_http_web.dart';

class GunduaApiClient {
  static const String baseUrl = String.fromEnvironment('GUNDUA_API_URL');
  static const _tokenKey = 'gundua_api_session';
  static const _storage = FlutterSecureStorage();
  static String? _sessionToken;
  static bool _active = false;
  static String? _accountId;
  static String? get accountId => _active ? _accountId : null;
  static int get sessionGeneration => _generation;
  static String get _signedOutKey =>
      'gundua_signed_out:${_baseUri.origin}${_baseUri.path}';
  static int _generation = 0;
  static final sessionExpired = ValueNotifier<int>(0);
  static bool get isConfigured => baseUrl.trim().isNotEmpty;
  Future<bool> get hasSession async => isConfigured && _active;
  static Uri get _baseUri =>
      Uri.base.resolve(baseUrl.replaceFirst(RegExp(r'/$'), ''));
  static String get _secureKey =>
      '$_tokenKey:${_baseUri.origin}${_baseUri.path}';

  Future<Map<String, dynamic>?> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey); // remove any old insecure bearer
    if (prefs.getBool(_signedOutKey) == true) {
      // A browser HttpOnly cookie cannot be removed while offline. Never
      // restore it automatically after the user chose to leave this device.
      if (kIsWeb) {
        try {
          await post('/auth/logout');
        } catch (_) {}
      }
      await clearSession();
      return null;
    }
    if (!kIsWeb) {
      _sessionToken = await _storage.read(key: _secureKey);
      if (_sessionToken == null) return null;
    }
    try {
      final result = await _request('GET', '/me', null, true) as Map;
      final user = Map<String, dynamic>.from(result['user'] as Map);
      _accountId = user['id'] as String;
      _generation++;
      _active = true;
      return user;
    } on GunduaApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      await clearSession();
      return null;
    }
  }

  Future<void> saveSession(String? token, {required String userId}) async {
    if (kIsWeb) {
      // Verify that the browser accepted the HttpOnly cookie before entering Home.
      try {
        final result = await _request('GET', '/me', null, true) as Map;
        if ((result['user'] as Map)['id'] != userId) {
          throw const GunduaConnectionException(
            ConnectionFailure.invalidResponse,
          );
        }
      } on GunduaApiException catch (error) {
        if (error.statusCode == 401) {
          throw StateError(
            'O navegador não aceitou a sessão. Usa a aplicação e a API no mesmo site e permite cookies.',
          );
        }
        rethrow;
      }
    } else {
      if (token == null || token.isEmpty) throw StateError('Sessão inválida.');
      await _storage.write(key: _secureKey, value: token);
      _sessionToken = token;
    }
    await (await SharedPreferences.getInstance()).remove(_signedOutKey);
    _accountId = userId;
    _generation++;
    _active = true;
  }

  Future<void> clearSession() async {
    _generation++;
    _active = false;
    _accountId = null;
    _sessionToken = null;
    if (!kIsWeb) await _storage.delete(key: _secureKey);
  }

  Future<bool> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_signedOutKey, true)) {
      throw const GunduaConnectionException(ConnectionFailure.localStorage);
    }
    var revoked = false;
    try {
      await post('/auth/logout');
      revoked = true;
    } on GunduaApiException catch (error) {
      revoked = error.statusCode == 401;
    } on GunduaConnectionException {
      /* local sign-out remains possible */
    } finally {
      await clearSession();
    }
    return revoked;
  }

  Future<Map<String, String>> authorizationHeaders({
    bool allowCookie = true,
  }) async {
    if (kIsWeb) return allowCookie ? {'X-Gundua-Session': 'cookie'} : {};
    if (!allowCookie) return {};
    final token = _sessionToken;
    return token == null ? {} : {'Authorization': 'Bearer $token'};
  }

  Future<dynamic> get(String path) => _request('GET', path);
  Future<dynamic> post(String path, [Map<String, dynamic>? body]) =>
      _request('POST', path, body);
  Future<dynamic> put(String path, [Map<String, dynamic>? body]) =>
      _request('PUT', path, body);
  Future<dynamic> patch(String path, [Map<String, dynamic>? body]) =>
      _request('PATCH', path, body);
  Future<dynamic> delete(String path, [Map<String, dynamic>? body]) =>
      _request('DELETE', path, body);

  Future<http.Response> send(
    String method,
    Uri uri, [
    Map<String, dynamic>? body,
    bool restore = false,
  ]) async {
    if (uri.origin != _baseUri.origin ||
        (uri.scheme != 'https' &&
            !(uri.scheme == 'http' &&
                ['localhost', '127.0.0.1', '::1'].contains(uri.host)))) {
      throw const GunduaConnectionException(ConnectionFailure.configuration);
    }
    final generation = _generation;
    final request = http.Request(method, uri)..followRedirects = false;
    final authPath = restore || uri.path.contains('/auth/');
    request.headers.addAll(
      await authorizationHeaders(allowCookie: _active || authPath),
    );
    if (_active && _accountId != null && !uri.path.contains('/auth/')) {
      request.headers['X-Gundua-Account'] = _accountId!;
    }
    if (generation != _generation) {
      throw const GunduaConnectionException(ConnectionFailure.sessionChanged);
    }
    request.headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final client = sessionHttpClient();
    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            Duration(seconds: uri.path.endsWith('/auth/logout') ? 8 : 20),
          );
      final authEntry =
          uri.path.endsWith('/auth/login') ||
          uri.path.endsWith('/auth/register') ||
          uri.path.endsWith('/auth/logout') ||
          uri.path.contains('/auth/password-reset/');
      if (response.statusCode == 401 &&
          !authEntry &&
          _active &&
          generation == _generation) {
        try {
          await clearSession();
        } finally {
          sessionExpired.value++;
        }
      }
      if (generation != _generation && response.statusCode != 401) {
        throw const GunduaConnectionException(ConnectionFailure.sessionChanged);
      }
      return response;
    } on TimeoutException {
      throw const GunduaConnectionException(ConnectionFailure.timeout);
    } on http.ClientException {
      throw const GunduaConnectionException(ConnectionFailure.network);
    } finally {
      client.close();
    }
  }

  Future<dynamic> _request(
    String method,
    String path, [
    Map<String, dynamic>? body,
    bool restore = false,
  ]) async {
    final base = baseUrl.replaceFirst(RegExp(r'/$'), '');
    try {
      final response = await send(
        method,
        Uri.base.resolve('$base$path'),
        body,
        restore,
      );
      dynamic payload;
      try {
        payload = response.body.isEmpty ? null : jsonDecode(response.body);
      } on FormatException {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          throw const GunduaConnectionException(
            ConnectionFailure.invalidResponse,
          );
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final code = response.statusCode;
        final message = code >= 500
            ? 'O servidor está temporariamente indisponível. Tenta novamente.'
            : code == 429
            ? 'Demasiadas tentativas. Tenta mais tarde.'
            : payload is Map && payload['error'] is String
            ? payload['error'] as String
            : 'Não foi possível concluir o pedido.';
        throw GunduaApiException(code, message);
      }
      if (payload is! Map && payload is! List && response.statusCode != 204) {
        throw const GunduaConnectionException(
          ConnectionFailure.invalidResponse,
        );
      }
      return payload;
    } on GunduaApiException {
      rethrow;
    } on GunduaConnectionException {
      rethrow;
    } on FormatException {
      throw const GunduaConnectionException(ConnectionFailure.configuration);
    } catch (_) {
      throw const GunduaConnectionException(ConnectionFailure.unexpected);
    }
  }
}

enum ConnectionFailure {
  network,
  timeout,
  invalidResponse,
  configuration,
  sessionChanged,
  localStorage,
  unexpected,
}

class GunduaConnectionException implements Exception {
  const GunduaConnectionException(this.kind);
  final ConnectionFailure kind;
  String get message => switch (kind) {
    ConnectionFailure.network => 'Não foi possível contactar o servidor. Verifica a ligação e tenta novamente.',
    ConnectionFailure.timeout =>
      'O servidor demorou demasiado a responder. Tenta novamente.',
    ConnectionFailure.invalidResponse =>
      'O servidor devolveu uma resposta inválida. Tenta novamente.',
    ConnectionFailure.configuration => 'Não foi possível ligar à API. Verifica a configuração HTTPS do servidor.',
    ConnectionFailure.sessionChanged =>
      'A sessão mudou. Volta a abrir esta página.',
    ConnectionFailure.localStorage =>
      'Não foi possível guardar a alteração neste dispositivo.',
    ConnectionFailure.unexpected =>
      'Não foi possível concluir o pedido. Tenta novamente.',
  };
  @override
  String toString() => message;
}

class GunduaApiException implements Exception {
  final int statusCode;
  final String message;
  const GunduaApiException(this.statusCode, this.message);
  @override
  String toString() => message;
}
