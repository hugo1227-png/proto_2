import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:proto_2/services/demo_friends_store.dart';
import 'package:proto_2/widgets/demo_friends.dart';
import 'package:proto_2/theme/gundua_theme.dart';

void main() {
  testWidgets(
    'Requests, search and profile share demo state on a mobile viewport',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = DemoFriendsStore();
      await store.load();
      await tester.pumpWidget(
        MaterialApp(
          theme: GunduaTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(child: DemoFriendsFeed(store: store)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Todos os amigos'), findsOneWidget);
      await tester.tap(find.text('Pedidos pendentes'));
      await tester.pumpAndSettle();
      expect(find.text('Tiago Ferreira'), findsOneWidget);
      final tiago = find.byKey(const ValueKey('tiago'));
      await tester.tap(
        find.descendant(of: tiago, matching: find.text('Aceitar')),
      );
      await tester.pumpAndSettle();
      expect(store.status('tiago'), Friendship.friend);
      expect(find.text('Tiago Ferreira'), findsNothing);
      await tester.tap(find.text('Todos os amigos'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'tiago');
      await tester.pumpAndSettle();
      expect(find.text('Tiago Ferreira'), findsOneWidget);
      await tester.tap(find.text('Ver perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Amigo'), findsOneWidget);
      expect(find.text('Atividade recente'), findsOneWidget);
      await tester.tap(find.text('Voltar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sugestões / Descobrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Sofia');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adicionar amigo'));
      await tester.pumpAndSettle();
      expect(find.text('Pedido enviado'), findsOneWidget);
      expect(store.status('sofia'), Friendship.outgoing);
      expect(tester.takeException(), isNull);
      await store.saved;
      await tester.pumpWidget(const SizedBox.shrink());
      store.dispose();
    },
  );
}
