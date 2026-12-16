import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/place.dart';

/// Local alpha interactions, not a real friends backend.
class SocialStore extends ChangeNotifier {
  SocialStore._();
  static final instance = SocialStore._();

  static const _key = 'gundua_social_demo_v1';
  final Set<String> _following = {};
  final Set<String> _likes = {};

  bool isFollowing(String id) => _following.contains(id);
  bool isLiked(String id) => _likes.contains(id);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = jsonDecode(prefs.getString(_key) ?? '{}');
      if (raw is Map) {
        _following.addAll(
          (raw['following'] as List? ?? []).map((item) => '$item'),
        );
        _likes.addAll((raw['likes'] as List? ?? []).map((item) => '$item'));
      }
    } catch (_) {
      // Ignore corrupt demonstration preferences.
    }
    notifyListeners();
  }

  Future<void> toggleFollow(String id) async {
    if (!_following.add(id)) _following.remove(id);
    notifyListeners();
    await _persist();
  }

  Future<void> toggleLike(String id) async {
    if (!_likes.add(id)) _likes.remove(id);
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({'following': _following.toList(), 'likes': _likes.toList()}),
    );
  }
}

class DemoExplorer {
  const DemoExplorer({
    required this.id,
    required this.name,
    required this.city,
    required this.categories,
    required this.favoritePlaces,
    required this.initials,
    this.followers = 0,
    this.following = 0,
    this.reviews = 0,
    this.photoUrl,
  });

  final String id;
  final String name;
  final String city;
  final Set<String> categories;
  final Set<String> favoritePlaces;
  final String initials;
  final int followers;
  final int following;
  final int reviews;
  final String? photoUrl;
}

/// Uses repeatable random sampling of real local interests (favorites/visits)
/// against illustrative explorers. Not a real social matching service.
class MonteCarloMatcher {
  static int? match({
    required DemoExplorer explorer,
    required List<Place> favorites,
    required List<Place> visits,
    String selectedCity = '',
  }) {
    final interests = [...favorites, ...visits];
    if (interests.isEmpty && selectedCity.isEmpty) return null;
    final sample = Random(
      explorer.id.codeUnits.fold<int>(
        53,
        (acc, char) => (acc * 31 + char) & 0x7fffffff,
      ),
    );
    final categories = interests
        .map((place) => _normalizeCategory(place.category))
        .toList();
    final ids = favorites.map((place) => place.name.toLowerCase()).toSet();
    final sharedFavorite = ids
        .intersection(
          explorer.favoritePlaces.map((name) => name.toLowerCase()).toSet(),
        )
        .isNotEmpty;
    final near =
        selectedCity.isNotEmpty &&
        selectedCity.toLowerCase().contains(explorer.city.toLowerCase());

    var matches = 0;
    const trials = 320;
    for (var i = 0; i < trials; i++) {
      final sharedCategory =
          categories.isNotEmpty &&
          explorer.categories.contains(
            categories[sample.nextInt(categories.length)],
          );
      final choice = sample.nextDouble();
      final hit = choice < .55
          ? sharedCategory
          : choice < .85
          ? sharedFavorite
          : near;
      if (hit) matches++;
    }
    return (100 * matches / trials).round();
  }

  static String _normalizeCategory(String value) {
    final category = value.toLowerCase();
    if (category.contains('muse')) return 'Museus';
    if (category.contains('restaur')) return 'Restaurantes';
    if (category.contains('nature') || category.contains('jardim')) {
      return 'Natureza';
    }
    if (category.contains('monument')) return 'Monumentos';
    if (category.contains('cultur')) return 'Cultura';
    if (category.contains('praia')) return 'Praias';
    return value;
  }
}
