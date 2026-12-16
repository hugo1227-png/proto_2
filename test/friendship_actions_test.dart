import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto_2/services/social_api_service.dart';
import 'package:proto_2/widgets/friendship_actions.dart';

class FakeFriends extends SocialApiService {
  String state = 'none';
  final actions = <String>[];
  @override
  Future<String> friendship(String id) async => state;
  @override
  Future<String> friendAction(String id, String action) async {
    actions.add(action);
    state = switch (action) {
      'request' => 'outgoing',
      'accept' => 'friends',
      _ => 'none',
    };
    return state;
  }
}

void main() {
  testWidgets('send and cancel a request, using the server result', (
    tester,
  ) async {
    final api = FakeFriends();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FriendshipActions(personId: 'b', api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar amigo'));
    await tester.pumpAndSettle();
    expect(find.text('Pedido enviado'), findsOneWidget);
    await tester.tap(find.text('Cancelar pedido'));
    await tester.pumpAndSettle();
    expect(find.text('Adicionar amigo'), findsOneWidget);
    expect(api.actions, ['request', 'cancel']);
  });
  testWidgets('accept a received request', (tester) async {
    final api = FakeFriends()..state = 'incoming';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FriendshipActions(personId: 'a', api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Recusar'), findsOneWidget);
    await tester.tap(find.text('Aceitar'));
    await tester.pumpAndSettle();
    expect(find.text('Amigos'), findsOneWidget);
    expect(api.actions, ['accept']);
  });
}
