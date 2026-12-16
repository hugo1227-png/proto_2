import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto_2/models/place.dart';
import 'package:proto_2/theme/gundua_theme.dart';
import 'package:proto_2/widgets/action_feedback.dart';
import 'package:proto_2/widgets/place_carousel_card.dart';
import 'package:proto_2/widgets/place_result_tile.dart';

void main() {
  test('Nested radius never becomes negative and brand contrast passes AA', () {
    expect(GunduaTheme.nestedRadius(18, 12), 6);
    expect(GunduaTheme.nestedRadius(8, 12), 0);
    double contrast(Color a, Color b) {
      final x = a.computeLuminance();
      final y = b.computeLuminance();
      return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
    }

    expect(
      contrast(GunduaTheme.accent, Colors.white),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(GunduaTheme.muted, GunduaTheme.canvas),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('Favorite feedback uses the actual active and busy states', (
    tester,
  ) async {
    Widget app(bool active, bool busy) => MaterialApp(
      theme: GunduaTheme.light(),
      home: Scaffold(
        body: Center(
          child: ActionFeedback(active: active, busy: busy),
        ),
      ),
    );
    await tester.pumpWidget(app(false, false));
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    await tester.pumpWidget(app(true, true));
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpWidget(app(true, false));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('Long place names wrap in mobile list and carousel cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const place = Place(
      id: 'test',
      name: 'Museu Nacional de Arte Antiga de Lisboa e suas coleções',
      address: 'Rua das Janelas Verdes, Lisboa',
      category: 'museum',
      latitude: 38.7,
      longitude: -9.1,
      distanceMeters: 1420,
      rating: 4.7,
      reviewCount: 123,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: GunduaTheme.light(),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              PlaceResultTile(
                place: place,
                onTap: () {},
                onFavorite: () {},
                isFavorite: false,
              ),
              Center(
                child: SizedBox(
                  width: 232,
                  height: 286,
                  child: PlaceCarouselCard(
                    place: place,
                    onTap: () {},
                    onFavorite: () {},
                    isFavorite: false,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text(place.name), findsNWidgets(2));
    expect(find.text('1.4 km'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
