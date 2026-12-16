import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gundua_api_client.dart';
import 'profile_service.dart';

const travelCatalog = <String, Map<String, String>>{
  'interests': {
    'fotografia': 'Fotografia',
    'gastronomia': 'Gastronomia',
    'natureza': 'Natureza',
    'cultura': 'Cultura',
    'aventura': 'Aventura',
    'desporto': 'Desporto',
    'arte': 'Arte',
    'historia': 'História',
    'musica': 'Música',
    'praias': 'Praias',
    'arquitetura': 'Arquitetura',
    'compras': 'Compras',
  },
  'styles': {
    'mochila': 'Mochila às costas',
    'luxo': 'Luxo',
    'economico': 'Económico',
    'slow': 'Slow travel',
    'familiar': 'Familiar',
    'aventura': 'Aventura',
    'urbano': 'Urbano',
    'sustentavel': 'Sustentável',
  },
  'categories': {
    'destinos': 'Destinos',
    'experiencias': 'Experiências',
    'alojamento': 'Alojamento',
    'restaurantes': 'Restaurantes',
    'trilhos': 'Trilhos',
    'museus': 'Museus',
    'monumentos': 'Monumentos',
    'praias': 'Praias',
    'parques': 'Parques',
    'compras': 'Compras',
  },
};

class TravelPreferences {
  TravelPreferences([Map? data])
    : choices = {
        for (final key in travelCatalog.keys)
          key: ((data?[key] as List?) ?? [])
              .whereType<String>()
              .where(travelCatalog[key]!.containsKey)
              .toSet(),
      },
      matching = data?['matching'] == true,
      completed = data?['completed'] == true;
  final Map<String, Set<String>> choices;
  bool matching, completed;
  Map<String, dynamic> toJson() => {
    for (final entry in choices.entries) entry.key: entry.value.toList(),
    'matching': matching,
    'completed': completed,
  };
  static double? affinity(TravelPreferences a, TravelPreferences b) {
    var sum = 0.0;
    var count = 0;
    for (final key in travelCatalog.keys) {
      final x = a.choices[key]!, y = b.choices[key]!;
      final union = x.union(y);
      if (union.isEmpty) continue;
      count++;
      sum += x.intersection(y).length / union.length;
    }
    return count == 0 ? null : sum / count * 100;
  }
}

class TravelPreferencesService {
  static final changed = ValueNotifier<int>(0);
  final _api = GunduaApiClient();
  Future<String> _localKey() async =>
      'travel_preferences:${(await ProfileService().getProfile())['email']}';
  Future<TravelPreferences> load() async {
    if (GunduaApiClient.isConfigured) {
      return TravelPreferences(await _api.get('/me/preferences') as Map);
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _localKey());
    return TravelPreferences(raw == null ? null : jsonDecode(raw) as Map);
  }

  Future<void> save(TravelPreferences value) async {
    value.completed = true;
    if (GunduaApiClient.isConfigured) {
      await _api.put('/me/preferences', value.toJson());
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(await _localKey(), jsonEncode(value.toJson()));
    }
    changed.value++;
  }
}

const _preferenceSignals = <String, List<String>>{
  'fotografia': ['monumento', 'natureza', 'praia', 'arquitetura'],
  'gastronomia': ['restaurante', 'mercado'],
  'natureza': ['natureza', 'trilho', 'praia'],
  'cultura': ['cultura', 'museu', 'monumento'],
  'aventura': ['trilho', 'natureza', 'desporto'],
  'desporto': ['desporto', 'trilho'],
  'arte': ['museu', 'cultura'],
  'historia': ['museu', 'monumento'],
  'musica': ['cultura'],
  'praias': ['praia'],
  'arquitetura': ['monumento', 'arquitetura'],
  'compras': ['compras', 'mercado'],
  'mochila': ['trilho', 'natureza', 'alojamento'],
  'luxo': ['alojamento', 'restaurante'],
  'economico': ['natureza', 'praca', 'trilho'],
  'slow': ['natureza', 'cultura', 'mercado'],
  'familiar': ['natureza', 'museu', 'praia'],
  'urbano': ['praca', 'cultura', 'restaurante'],
  'sustentavel': ['natureza', 'trilho', 'mercado'],
  'destinos': ['monumento', 'praca'],
  'experiencias': ['cultura', 'desporto'],
  'alojamento': ['alojamento'],
  'restaurantes': ['restaurante'],
  'trilhos': ['trilho'],
  'museus': ['museu'],
  'monumentos': ['monumento'],
  'parques': ['natureza'],
};
Map<String, double> localTravelWeights(TravelPreferences p) {
  final weights = <String, double>{};
  for (final entry in p.choices.entries) {
    for (final choice in entry.value) {
      for (final category in _preferenceSignals[choice] ?? const <String>[]) {
        weights[category] =
            (weights[category] ?? 0.0) +
            (entry.key == 'categories' ? 8.0 : 4.0);
      }
    }
  }
  return weights;
}
