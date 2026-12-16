import 'package:flutter_test/flutter_test.dart';
import 'package:proto_2/models/place.dart';
import 'package:proto_2/services/discovery_service.dart';

void main() {
  const museum = Place(
    id: 'museum',
    name: 'Museu',
    address: 'Lisboa',
    category: 'entertainment.museum',
    latitude: 38.72,
    longitude: -9.14,
    distanceMeters: 3000,
  );
  const park = Place(
    id: 'park',
    name: 'Jardim',
    address: 'Lisboa',
    category: 'Natureza',
    latitude: 38.72,
    longitude: -9.14,
    distanceMeters: 100,
  );
  test('personalized ranking favors interests and filters visited places', () {
    final result = DiscoveryService.rank([museum, park], {'museu': 9}, {});
    expect(result.personalized, isTrue);
    expect(result.places.first.id, 'museum');
    final next = DiscoveryService.rank([museum, park], {'museu': 9}, {
      'place-museum',
    });
    expect(next.places.single.id, 'park');
    expect(next.personalized, isFalse);
  });
  test('cold start falls back to proximity, not invented interests', () {
    final result = DiscoveryService.rank([museum, park], {}, {});
    expect(result.personalized, isFalse);
    expect(result.places.first.id, 'park');
  });
  test(
    'search categories are inferred only from a category or matching result',
    () {
      expect(DiscoveryService.searchSignal('Museus', 'Todos', []), 'museu');
      expect(DiscoveryService.searchSignal('', 'Praças', []), 'praca');
      expect(
        DiscoveryService.searchSignal('Lisboa', 'Todos', [museum]),
        isNull,
      );
      expect(
        DiscoveryService.searchSignal('Museu', 'Todos', [museum]),
        'museu',
      );
      expect(DiscoveryService.searchSignal('', 'Todos', []), isNull);
    },
  );
  test('collaborative ranking supplements sparse personal history', () {
    final result = DiscoveryService.rank(
      [museum, park],
      {},
      {},
      community: {'museum': 0.9},
    );
    expect(result.collaborative, isTrue);
    expect(result.personalized, isTrue);
    expect(result.places.first.id, 'museum');
    final next = DiscoveryService.rank(
      [museum, park],
      {},
      {'place-museum'},
      community: {'museum': 0.9},
    );
    expect(next.collaborative, isFalse);
    expect(next.places.single.id, 'park');
  });
  test('dismissed place never returns, similar categories rank lower', () {
    final hidden = DiscoveryService.rank(
      [museum, park],
      {'museu': 9},
      {},
      dismissed: {'place-museum'},
    );
    expect(hidden.places.map((p) => p.id), ['park']);
    final penalized = DiscoveryService.rank(
      [museum, park],
      {},
      {},
      penalties: {'natureza': 0.6},
    );
    expect(penalized.places.first.id, 'museum');
  });
}
