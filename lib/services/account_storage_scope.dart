import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gundua_api_client.dart';

/// Capture the scope once per operation, before network awaits. Legacy global
/// history is deliberately not imported: its owner is unknown.
class AccountStorageScope {
  const AccountStorageScope._(this.identity, this.generation);
  final String identity;
  final int generation;
  String key(String base) =>
      '$base:v2:${sha256.convert(utf8.encode(identity))}';
  static Future<AccountStorageScope> capture() async {
    final generation = GunduaApiClient.sessionGeneration;
    if (GunduaApiClient.isConfigured) {
      final user = GunduaApiClient.accountId;
      return AccountStorageScope._(
        'api:${GunduaApiClient.baseUrl}:${user ?? "guest"}',
        generation,
      );
    }
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getBool('gundua_local_auth_logged_in') == true
        ? prefs.getString('gundua_profile_email')
        : null;
    return AccountStorageScope._('local:${email ?? "guest"}', generation);
  }

  Future<bool> isCurrent() async {
    final current = await capture();
    return identity == current.identity && generation == current.generation;
  }
}
