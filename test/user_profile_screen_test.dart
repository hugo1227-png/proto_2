import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:proto_2/screens/user_profile_screen.dart';
import 'package:proto_2/services/social_demo_data.dart';
import 'package:proto_2/services/social_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Friend profile shows statistics and follow action', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await SocialStore.instance.load();
    final explorer = SocialDemoData.explorers.first;

    await tester.pumpWidget(
      MaterialApp(home: UserProfileScreen(explorer: explorer)),
    );
    expect(find.text(explorer.name), findsOneWidget);
    expect(find.text('Seguidores'), findsOneWidget);
    expect(find.text('Avaliações'), findsOneWidget);
    expect(find.text('Seguir'), findsOneWidget);

    await tester.tap(find.text('Seguir'));
    await tester.pump(const Duration(milliseconds: 280));
    expect(find.text('Seguindo'), findsOneWidget);
  });
}
