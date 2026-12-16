import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:proto_2/screens/post_login_screen.dart';
import 'package:proto_2/screens/travel_onboarding_screen.dart';
import 'package:proto_2/services/travel_preferences.dart';

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'gundua_profile_email': 'explorador@example.test',
      'gundua_local_auth_logged_in': true,
    }),
  );

  Future<void> open(
    WidgetTester tester, {
    Future<TravelPreferences> Function()? loader,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PostLoginScreen(
          loadPreferences: loader,
          homeBuilder: (_) => const Scaffold(body: Text('HOME')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'First login shows dedicated onboarding before Home and saves all three groups',
    (tester) async {
      await open(tester);
      expect(find.byType(TravelOnboardingScreen), findsOneWidget);
      expect(find.text('HOME'), findsNothing);
      await tapText(tester, 'Fotografia');
      await tapText(tester, 'Continuar');
      await tapText(tester, 'Slow travel');
      await tapText(tester, 'Continuar');
      await tapText(tester, 'Museus');
      await tester.ensureVisible(find.byType(SwitchListTile));
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tapText(tester, 'Guardar preferências');
      final value = await TravelPreferencesService().load();
      expect(value.completed, isTrue);
      expect(value.matching, isTrue);
      expect(value.choices['interests'], {'fotografia'});
      expect(value.choices['styles'], {'slow'});
      expect(value.choices['categories'], {'museus'});
      expect(find.text('HOME'), findsOneWidget);
      expect(find.byType(TravelOnboardingScreen), findsNothing);
    },
  );

  testWidgets(
    'Skipping persists completion and the next login opens Home directly',
    (tester) async {
      await open(tester);
      await tapText(tester, 'Saltar');
      final value = await TravelPreferencesService().load();
      expect(value.completed, isTrue);
      expect(value.matching, isFalse);
      expect(find.text('HOME'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await open(tester);
      expect(find.byType(TravelOnboardingScreen), findsNothing);
      expect(find.text('HOME'), findsOneWidget);
    },
  );

  testWidgets(
    'Existing completed preferences bypass onboarding without being overwritten',
    (tester) async {
      await TravelPreferencesService().save(
        TravelPreferences({
          'interests': ['fotografia'],
          'matching': true,
        }),
      );
      await open(tester);
      expect(find.text('HOME'), findsOneWidget);
      expect(find.byType(TravelOnboardingScreen), findsNothing);
      final value = await TravelPreferencesService().load();
      expect(value.choices['interests'], {'fotografia'});
      expect(value.matching, isTrue);
    },
  );

  testWidgets('Preference read failure can be retried before entering Home', (
    tester,
  ) async {
    var attempts = 0;
    await open(
      tester,
      loader: () async {
        if (++attempts == 1) throw StateError('offline');
        return TravelPreferences({'completed': true});
      },
    );
    expect(find.text('HOME'), findsNothing);
    await tapText(tester, 'Tentar novamente');
    expect(find.text('HOME'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets(
    'Preference editor retains selections, hides skip and can cancel without saving',
    (tester) async {
      await TravelPreferencesService().save(
        TravelPreferences({
          'interests': ['fotografia'],
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => const TravelOnboardingScreen(),
                  ),
                ),
                child: const Text('Editar'),
              ),
            ),
          ),
        ),
      );
      await tapText(tester, 'Editar');
      expect(find.text('Saltar'), findsNothing);
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'Fotografia'))
            .selected,
        isTrue,
      );
      await tapText(tester, 'Fotografia');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect((await TravelPreferencesService().load()).choices['interests'], {
        'fotografia',
      });
      expect(find.text('Editar'), findsOneWidget);
    },
  );
}
