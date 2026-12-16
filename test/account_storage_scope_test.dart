import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:proto_2/services/weekly_highlights_service.dart';
import 'package:proto_2/services/recently_viewed_service.dart';
import 'package:proto_2/services/place_search_service.dart';
import 'package:proto_2/services/location_service.dart';
import 'package:proto_2/services/gundua_api_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<void> account(String? email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('gundua_local_auth_logged_in', email != null);
    if (email != null) await prefs.setString('gundua_profile_email', email);
  }

  const museum = {'placeId': 'm', 'name': 'Museu'};
  const park = {'placeId': 'p', 'name': 'Parque'};
  test('weekly history, recently viewed and searches are isolated by account and guest', () async {
    final weekly = WeeklyHighlightsService(),
        recent = RecentlyViewedService(),
        search = SearchHistoryService();
    final now = DateTime(2026, 12, 13, 12);
    await account('a@example.test');
    await weekly.recordView(museum, at: now);
    await recent.addPlace(museum);
    await search.add(placeQuery: 'Museu', locationQuery: 'Lisboa');
    await account('b@example.test');
    expect(await weekly.mostViewedByMe(at: now), isNull);
    expect(await recent.getRecentlyViewed(), isEmpty);
    expect(await search.getRecentSearches(), isEmpty);
    await weekly.recordView(park, at: now);
    await recent.addPlace(park);
    await account(null);
    expect(await weekly.mostViewedByMe(at: now), isNull);
    expect(await recent.getRecentlyViewed(), isEmpty);
    await account('a@example.test');
    expect((await weekly.mostViewedByMe(at: now))?['name'], 'Museu');
    expect((await recent.getRecentlyViewed()).single['name'], 'Museu');
    expect((await search.getRecentSearches()).single['placeQuery'], 'Museu');
  });
  test('legacy history with unknown owner is not imported', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'gundua_recently_viewed_places',
      '[{"name":"Outro utilizador"}]',
    );
    await account('a@example.test');
    expect(await RecentlyViewedService().getRecentlyViewed(), isEmpty);
  });
  test('selected location is not shared between accounts', () async {
    final service = LocationPreferenceService();
    await account('a@example.test');
    await service.save(
      const AppLocation(
        label: 'Lisboa',
        latitude: 38.7,
        longitude: -9.1,
        isDeviceLocation: false,
      ),
    );
    await account('b@example.test');
    expect(await service.getSelected(), isNull);
    await account('a@example.test');
    expect((await service.getSelected())?.label, 'Lisboa');
    await service.clear();
    expect(await service.getSelected(), isNull);
  });
  test('connection failure types expose friendly distinct messages', () {
    const network = GunduaConnectionException(ConnectionFailure.network),
        timeout = GunduaConnectionException(ConnectionFailure.timeout),
        invalid = GunduaConnectionException(ConnectionFailure.invalidResponse);
    expect(network.message, isNot(timeout.message));
    expect(timeout.message, contains('demasiado'));
    expect(invalid.message, contains('inválida'));
    expect(
      const GunduaApiException(503, 'Indisponível').toString(),
      'Indisponível',
    );
  });
}
