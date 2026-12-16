import 'package:geolocator/geolocator.dart';

import '../models/place.dart';
import 'favorites_service.dart';
import 'context_search.dart';
import 'gundua_api_client.dart';
import 'location_service.dart';
import 'travel_preferences.dart';
import 'place_service.dart';

class DiscoveryResult {
  const DiscoveryResult(
    this.places,
    this.personalized, {
    this.collaborative = false,
  });
  final List<Place> places;
  final bool personalized;
  final bool collaborative;
}

class DiscoveryService {
  Set<String> _dismissed = {};
  Map<String, double> _penalties = {};
  bool _loadedFeedback = false;
  static String category(String value) {
    var s = value.toLowerCase().trim();
    const accents = {
      'á': 'a',
      'à': 'a',
      'ã': 'a',
      'â': 'a',
      'é': 'e',
      'ê': 'e',
      'í': 'i',
      'ó': 'o',
      'ô': 'o',
      'õ': 'o',
      'ú': 'u',
      'ç': 'c',
    };
    accents.forEach((key, replacement) => s = s.replaceAll(key, replacement));
    if (RegExp('alojamento|accommodation|hotel|hostel').hasMatch(s)) {
      return 'alojamento';
    }
    if (RegExp('trilho|hiking|trail').hasMatch(s)) return 'trilho';
    if (RegExp('desporto|sport').hasMatch(s)) return 'desporto';
    if (RegExp('mercado|market').hasMatch(s)) return 'mercado';
    if (RegExp('compras|commercial|shopping').hasMatch(s)) return 'compras';
    if (s.contains('muse')) return 'museu';
    if (RegExp('restaur|catering|food').hasMatch(s)) return 'restaurante';
    if (RegExp('nature|natural|jardim|garden|park|parque|leisure')
        .hasMatch(s)) {
      return 'natureza';
    }
    if (RegExp('praca|square').hasMatch(s)) return 'praca';
    if (RegExp('monument|sights|patrimonio|miradouro').hasMatch(s)) {
      return 'monumento';
    }
    if (RegExp('cultur|art_gallery').hasMatch(s)) return 'cultura';
    if (RegExp('praia|beach').hasMatch(s)) return 'praia';
    return s;
  }

  static DiscoveryResult rank(
    List<Place> candidates,
    Map<String, double> weights,
    Set<String> visited, {
    Map<String, double> community = const {},
    Set<String> dismissed = const {},
    Map<String, double> penalties = const {},
  }) {
    candidates = candidates
        .where(
          (p) => !dismissed.contains(FavoritesService().getPlaceId(p.toMap())),
        )
        .toList();
    final unseen = candidates
        .where(
          (p) => !visited.contains(FavoritesService().getPlaceId(p.toMap())),
        )
        .toList();
    final pool = unseen.isNotEmpty ? unseen : List<Place>.of(candidates);
    final maxWeight = weights.values.fold<double>(0, (a, b) => a > b ? a : b);
    double interest(Place p) => [p.category, ...p.categories]
        .map((c) => weights[category(c)] ?? 0.0)
        .fold<double>(0, (a, b) => a > b ? a : b);
    final collaborative = pool.any((p) => (community[p.id] ?? 0) > 0);
    final personal = maxWeight > 0 && pool.any((p) => interest(p) > 0);
    double score(Place p) {
      final i = maxWeight > 0 ? interest(p) / maxWeight : 0.0;
      final d = 1 - ((p.distanceMeters ?? 20000) / 20000).clamp(0, 1);
      final c = (community[p.id] ?? 0).clamp(0, 1);
      final penalty = [p.category, ...p.categories]
          .map((c) => penalties[category(c)] ?? 0.0)
          .fold<double>(0, (a, b) => a > b ? a : b);
      if (!collaborative) return 0.75 * i + 0.25 * d - penalty;
      if (!personal) return 0.75 * c + 0.25 * d - penalty;
      return 0.50 * i + 0.25 * d + 0.25 * c - penalty;
    }

    final personalized = personal || collaborative;
    final ranked = pool
        .map((place) => (place: place, score: score(place)))
        .toList();
    ranked.sort((a, b) {
      final compared = b.score.compareTo(a.score);
      return compared != 0 ? compared : a.place.id.compareTo(b.place.id);
    });
    final top = ranked.take(12).map((entry) => entry.place).toList();
    return DiscoveryResult(
      top,
      personalized,
      collaborative:
          collaborative && top.any((p) => (community[p.id] ?? 0) > 0),
    );
  }

  static const filters = <String, String>{
    'museu': 'entertainment.museum',
    'restaurante': 'catering.restaurant',
    'natureza': 'natural,leisure.park',
    'monumento': 'tourism.sights',
    'cultura': 'entertainment.culture',
    'praia': 'beach',
    'praca': 'tourism.sights.square',
    'alojamento': 'accommodation',
    'trilho': 'natural',
    'desporto': 'sport',
    'mercado': 'commercial.marketplace',
    'compras': 'commercial.shopping_mall',
  };

  static const _learnable = {
    'museu',
    'restaurante',
    'natureza',
    'monumento',
    'cultura',
    'praia',
    'praca',
  };

  static String? searchSignal(
    String query,
    String selectedCategory,
    List<Place> results,
  ) {
    if (selectedCategory != 'Todos') {
      final c = category(selectedCategory);
      if (_learnable.contains(c)) return c;
    }
    final text = query.trim().toLowerCase();
    if (text.isEmpty) return null;
    final direct = category(text);
    if (_learnable.contains(direct)) return direct;
    final intent = ContextSearch.parse(query);
    if (intent != null) {
      final categories = intent.filters
          .split(',')
          .map(category)
          .where(_learnable.contains)
          .toSet();
      if (categories.length == 1) return categories.first;
    }
    if (results.isEmpty) return null;
    final exact = results.where((p) => p.name.trim().toLowerCase() == text);
    if (exact.isNotEmpty) {
      final c = category(exact.first.category);
      return _learnable.contains(c) ? c : null;
    }
    return null;
  }

  Future<void> recordSearch(String? category) async {
    if (category == null ||
        !GunduaApiClient.isConfigured ||
        !await GunduaApiClient().hasSession) {
      return;
    }
    try {
      await GunduaApiClient().post('/me/discovery/search', {
        'category': category,
      });
    } catch (_) {
      /* A falha da personalização não impede a pesquisa. */
    }
  }

  Future<void> dismiss(Place place) async {
    await GunduaApiClient().post('/me/discovery/dismiss', {
      'place': {
        'placeId': place.id,
        'name': place.name,
        'category': place.category,
        'latitude': place.latitude,
        'longitude': place.longitude,
      },
    });
    if (_dismissed.add(FavoritesService().getPlaceId(place.toMap()))) {
      final c = category(place.category);
      _penalties[c] = ((_penalties[c] ?? 0) + 0.15).clamp(0, 0.6).toDouble();
    }
  }

  Future<DiscoveryResult> recommend(
    List<Place> candidates, {
    AppLocation? location,
  }) async {
    if (GunduaApiClient.isConfigured && await GunduaApiClient().hasSession) {
      try {
        final data = await GunduaApiClient().get('/me/discovery') as Map;
        final weights = (data['weights'] as Map).map(
          (key, value) => MapEntry(key.toString(), (value as num).toDouble()),
        );
        final visited = (data['visited'] as List)
            .map((id) => id.toString())
            .toSet();
        _dismissed = (data['dismissed'] as List? ?? [])
            .map((id) => id.toString())
            .toSet();
        _penalties = (data['penalties'] as Map? ?? {}).map(
          (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
        );
        _loadedFeedback = true;
        final pool = <String, Place>{for (final p in candidates) p.id: p};
        if (location != null) {
          final preferred =
              weights.entries
                  .where((e) => e.value > 0 && filters.containsKey(e.key))
                  .toList()
                ..sort((a, b) => b.value.compareTo(a.value));
          await Future.wait(
            preferred.take(2).map((entry) async {
              try {
                final rows = await PlaceService().getNearbyPlaces(
                  latitude: location.latitude,
                  longitude: location.longitude,
                  radiusMeters: 20000,
                  limit: 30,
                  categoryFilter: filters[entry.key]!,
                );
                for (final row in rows) {
                  final p = Place.fromMap(row);
                  if (p.latitude == 0 && p.longitude == 0) continue;
                  final distance = Geolocator.distanceBetween(
                    location.latitude,
                    location.longitude,
                    p.latitude,
                    p.longitude,
                  );
                  if (distance <= 20000) {
                    pool[p.id] = p.copyWith(distanceMeters: distance);
                  }
                }
              } catch (_) {
                /* Mantém os candidatos já obtidos. */
              }
            }),
          );
        }
        final community = <String, double>{};
        if (location != null) {
          try {
            final query = Uri(
              queryParameters: {
                'lat': '${location.latitude}',
                'lon': '${location.longitude}',
              },
            ).query;
            final data = await GunduaApiClient().get(
              '/me/discovery/community?$query',
            ) as Map;
            for (final item in (data['items'] as List).whereType<Map>()) {
              if (item['place'] is! Map || item['score'] is! num) continue;
              final row = Map<String, dynamic>.from(item['place'] as Map);
              if (row['latitude'] is! num || row['longitude'] is! num) continue;
              final p = Place.fromMap(row);
              final distance = Geolocator.distanceBetween(
                location.latitude,
                location.longitude,
                p.latitude,
                p.longitude,
              );
              if (!distance.isFinite || distance > 20000) continue;
              final score = (item['score'] as num).toDouble();
              if (!score.isFinite || score <= 0 || score > 1) continue;
              community[p.id] = score;
              pool[p.id] = (pool[p.id] ?? p).copyWith(distanceMeters: distance);
            }
          } catch (_) {
            /* A falta de avaliações ou de ligação não bloqueia For You. */
          }
        }
        return rank(
          pool.values.toList(),
          weights,
          visited,
          community: community,
          dismissed: _dismissed,
          penalties: _penalties,
        );
      } catch (_) {
        // Keep feedback already obtained in this account session. If none has been loaded,
        // do not present potentially rejected recommendations as fresh personalized results.
        return _loadedFeedback
            ? rank(
                candidates,
                {},
                {},
                dismissed: _dismissed,
                penalties: _penalties,
              )
            : const DiscoveryResult([], false);
      }
    }
    if (!GunduaApiClient.isConfigured) {
      try {
        return rank(
          candidates,
          localTravelWeights(await TravelPreferencesService().load()),
          {},
        );
      } catch (_) {}
    }
    return rank(candidates, {}, {});
  }
}
