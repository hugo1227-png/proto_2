import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:proto_2/models/place.dart';
import 'package:proto_2/services/community_places_store.dart';
import 'package:proto_2/services/social_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'A new place is immediately searchable and survives local reload',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = CommunityPlacesStore.instance;
      await store.load();
      final before = store.added.value;
      await store.add(
        name: 'Jardim da Turma',
        category: 'Jardim',
        address: 'Alfama, Lisboa',
        description: 'Jardim agradável perto do miradouro.',
        latitude: 38.71,
        longitude: -9.13,
      );
      expect(store.added.value, before + 1);
      expect(store.search(query: 'Jardim da Turma'), hasLength(1));
      expect(store.search(query: 'jardim', category: 'Natureza'), hasLength(1));
      expect(store.search(query: 'jardim', location: 'Lisboa'), hasLength(1));
      expect(store.search(query: 'jardim', category: 'Museus'), isEmpty);

      await store.load();
      expect(store.added.value, before + 1);
      expect(store.search(query: 'Jardim da Turma'), hasLength(1));
    },
  );

  test('Monte Carlo scores are repeatable and react to shared interests', () {
    const explorer = DemoExplorer(
      id: 'test-explorer',
      name: 'Viajante exemplo',
      initials: 'VE',
      city: 'Lisboa',
      categories: {'Museus'},
      favoritePlaces: {'Museu da Marioneta'},
    );
    const shared = Place(
      id: 'museum',
      name: 'Museu da Marioneta',
      category: 'Museu',
      address: 'Lisboa',
      latitude: 38.7,
      longitude: -9.1,
    );
    const different = Place(
      id: 'garden',
      name: 'Um jardim diferente',
      category: 'Natureza',
      address: 'Porto',
      latitude: 41.1,
      longitude: -8.6,
    );
    final close = MonteCarloMatcher.match(
      explorer: explorer,
      favorites: [shared],
      visits: [shared],
      selectedCity: 'Lisboa, Portugal',
    );
    final far = MonteCarloMatcher.match(
      explorer: explorer,
      favorites: [different],
      visits: [different],
      selectedCity: 'Porto',
    );
    expect(close, isNotNull);
    expect(close, greaterThan(far!));
    expect(
      MonteCarloMatcher.match(
        explorer: explorer,
        favorites: [shared],
        visits: [shared],
        selectedCity: 'Lisboa, Portugal',
      ),
      close,
    );
  });
}
