import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gundua_api_client.dart';

/// Shared catalogue in REST mode; local-only fallback in standalone mode.
class CommunityPlacesStore extends ChangeNotifier {
  CommunityPlacesStore._();
  static final instance = CommunityPlacesStore._();

  /// Only successful contributions trigger a nearby-content refresh.
  final added = ValueNotifier<int>(0);

  static const _key = 'gundua_contributed_places_v1';
  final List<Map<String, dynamic>> _places = [];

  List<Map<String, dynamic>> get places => List.unmodifiable(
    _places.map((place) => Map<String, dynamic>.from(place)),
  );

  Future<void> load() async {
    if (GunduaApiClient.isConfigured) {
      try {
        final response =
            await GunduaApiClient().get('/community/places') as Map;
        _places
          ..clear()
          ..addAll(
            (response['items'] as List).whereType<Map>().map(
              (entry) => Map<String, dynamic>.from(entry),
            ),
          );
        notifyListeners();
      } catch (error) {
        debugPrint('Catálogo comunitário indisponível: $error');
      }
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    try {
      final data = jsonDecode(prefs.getString(_key) ?? '[]');
      if (data is List) {
        _places
          ..clear()
          ..addAll(
            data.whereType<Map>().map(
              (entry) => Map<String, dynamic>.from(entry),
            ),
          );
      }
    } catch (_) {
      // A damaged device cache must never prevent the app from opening.
    }
    notifyListeners();
  }

  Future<void> add({
    required String name,
    required String category,
    required String address,
    required String description,
    String? imageDataUrl,
    required double latitude,
    required double longitude,
    String locality = '',
    String? priceLevel,
    bool? indoor,
  }) async {
    if (GunduaApiClient.isConfigured) {
      final result = await GunduaApiClient().post('/community/places', {
        'name': name.trim(),
        'category': category,
        'address': address.trim(),
        'description': description.trim(),
        'image': imageDataUrl,
        'latitude': latitude,
        'longitude': longitude,
        'locality': locality,
        'priceLevel': priceLevel,
        'indoor': indoor,
      }) as Map;
      _places.insert(0, Map<String, dynamic>.from(result));
      notifyListeners();
      added.value++;
      return;
    }
    final place = <String, dynamic>{
      'placeId': 'community-${DateTime.now().microsecondsSinceEpoch}',
      'name': name.trim(),
      'category': category,
      'categoryLabel': category,
      'categories': [_taxonomy(category)],
      'location': address.trim(),
      'locality': locality.isEmpty
          ? address.trim().split(',').last.trim()
          : locality,
      'latitude': latitude,
      'longitude': longitude,
      'lat': latitude,
      'lon': longitude,
      'description': description.trim(),
      'image': imageDataUrl,
      'userSubmitted': true,
      if (priceLevel != null)
        'priceRange': const {
          'free': 'Gratuito (comunidade)',
          'inexpensive': 'Económico (comunidade)',
          'moderate': 'Moderado (comunidade)',
          'expensive': 'Caro (comunidade)',
        }[priceLevel],
      'indoor': ?indoor,
      'createdAt': DateTime.now().toIso8601String(),
    };
    _places.insert(0, place);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_places));
    added.value++;
  }

  List<Map<String, dynamic>> search({
    String query = '',
    String category = 'Todos',
    String location = '',
  }) {
    final words = query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    final placeLocation = location.trim().toLowerCase();
    return places.where((place) {
      final text =
          '${place['name']} ${place['description']} '
                  '${place['location']} ${place['category']}'
              .toLowerCase();
      final matchesText = words.every(text.contains);
      final matchesLocation =
          placeLocation.isEmpty ||
          (place['location'] as String).toLowerCase().contains(placeLocation) ||
          ((place['locality'] ?? '').toString().isNotEmpty &&
              placeLocation.contains(
                (place['locality'] ?? '').toString().toLowerCase(),
              ));
      return matchesText &&
          matchesLocation &&
          (category == 'Todos' ||
              _categoryGroup(place['category'] as String) == category);
    }).toList();
  }

  static String _categoryGroup(String value) {
    const mapping = {
      'Restaurante': 'Restaurantes',
      'Museu': 'Museus',
      'Monumento': 'Monumentos',
      'Jardim': 'Natureza',
      'Natureza': 'Natureza',
      'Cultura': 'Cultura',
      'Praia': 'Praias',
      'Praça': 'Praças',
    };
    return mapping[value] ?? value;
  }

  static String _taxonomy(String category) {
    const categories = {
      'Restaurante': 'catering.restaurant',
      'Museu': 'entertainment.museum',
      'Monumento': 'tourism.sights',
      'Jardim': 'leisure.park',
      'Natureza': 'natural',
      'Cultura': 'entertainment.culture',
      'Praia': 'beach',
      'Praça': 'tourism.sights.square',
    };
    return categories[category] ?? 'tourism.attraction';
  }
}
