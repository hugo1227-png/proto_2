import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'gundua_api_client.dart';
import 'account_storage_scope.dart';

/// Histórico de visualizações do próprio dispositivo. Não representa
/// estatísticas globais de visitantes nem lugares físicos frequentados.
class WeeklyHighlightsService {
  static const _key = 'gundua_weekly_place_views';

  Future<void> recordView(Map<String, dynamic> place, {DateTime? at}) async {
    final scope = await AccountStorageScope.capture();
    if (!await scope.isCurrent()) return;
    final prefs = await SharedPreferences.getInstance();
    final now = at ?? DateTime.now();
    final recent = await _events(now, scope);
    recent.insert(0, {'time': now.toIso8601String(), 'place': place});
    if (!await scope.isCurrent()) return;
    await prefs.setString(
      scope.key(_key),
      jsonEncode(recent.take(500).toList()),
    );
    // Record local viewing even if the server is unreachable. Do not retry
    // POST automatically; it may already have committed before a timeout.
    if (await scope.isCurrent() &&
        GunduaApiClient.isConfigured &&
        await GunduaApiClient().hasSession) {
      await GunduaApiClient().post('/me/views', {'place': place});
    }
  }

  /// A API conta marcações explícitas de visitas de todos os participantes.
  /// Não mede presença GPS nem número físico de visitantes.
  Future<Map<String, dynamic>?> communityMostVisited() async {
    if (!GunduaApiClient.isConfigured) return null;
    final data =
        await GunduaApiClient().get('/analytics/weekly?metric=visits') as Map;
    final result = data['result'];
    if (result is! Map) return null;
    final place = result['place'];
    if (place is! Map) return null;
    return {
      ...Map<String, dynamic>.from(place),
      'weeklyCommunityVisitCount': result['count'],
    };
  }

  Future<Map<String, dynamic>?> mostViewedByMe({DateTime? at}) async {
    final scope = await AccountStorageScope.capture();
    final events = await _events(at ?? DateTime.now(), scope);
    if (!await scope.isCurrent()) return null;
    final counts = <String, int>{};
    final places = <String, Map<String, dynamic>>{};
    for (final event in events) {
      final place = event['place'];
      if (place is! Map) continue;
      final data = Map<String, dynamic>.from(place);
      final id =
          (data['placeId'] ??
                  data['place_id'] ??
                  '${data['name']}_${data['latitude']}_${data['longitude']}')
              .toString();
      counts[id] = (counts[id] ?? 0) + 1;
      places[id] = data;
    }
    if (counts.isEmpty) return null;
    final best = counts.keys.reduce((a, b) => counts[a]! >= counts[b]! ? a : b);
    return {...places[best]!, 'weeklyViewCountOnDevice': counts[best]};
  }

  Future<List<Map<String, dynamic>>> _events(
    DateTime now,
    AccountStorageScope scope,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(scope.key(_key));
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final since = now.subtract(const Duration(days: 7));
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((event) {
            final date = DateTime.tryParse((event['time'] ?? '').toString());
            return date != null && !date.isBefore(since) && !date.isAfter(now);
          })
          .toList();
    } catch (_) {
      return [];
    }
  }
}
