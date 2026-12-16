import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:proto_2/services/demo_friends_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Eight distinct profiles, each with valid posts and avatar path', () {
    final profiles = [DemoNetwork.me, ...DemoNetwork.people];
    expect(profiles.length, 8);
    expect(profiles.map((p) => p.id).toSet().length, 8);
    for (final p in profiles) {
      expect(p.avatar, 'assets/demo/${p.id}.jpg');
      expect(p.posts, isNotEmpty);
      for (final post in p.posts) {
        expect(post.place['name'], isNotEmpty);
      }
    }
  });
  test('Accept, decline, remove, send, cancel and persist', () async {
    final store = DemoFriendsStore();
    await store.load();
    expect(store.count(Friendship.friend), 3);
    expect(store.count(Friendship.incoming), 2);
    expect(store.visible(2, '').length, 2);
    expect(store.change('tiago', Friendship.friend), isTrue);
    expect(store.count(Friendship.friend), 4);
    expect(store.count(Friendship.incoming), 1);
    expect(store.change('ines', Friendship.dismissed), isTrue);
    expect(store.count(Friendship.incoming), 0);
    expect(store.change('sofia', Friendship.outgoing), isTrue);
    expect(store.change('sofia', Friendship.friend), isFalse);
    expect(store.change('daniel', Friendship.suggestion), isTrue);
    expect(store.change('marta', Friendship.suggestion), isTrue);
    store.toggleLike('sofia-1');
    await store.saved;
    final reopened = DemoFriendsStore();
    await reopened.load();
    expect(reopened.status('tiago'), Friendship.friend);
    expect(reopened.status('ines'), Friendship.dismissed);
    expect(reopened.status('sofia'), Friendship.outgoing);
    expect(reopened.liked('sofia-1'), isTrue);
    reopened.reset();
    await reopened.saved;
    expect(reopened.count(Friendship.friend), 3);
    expect(reopened.count(Friendship.incoming), 2);
    expect(reopened.liked('sofia-1'), isFalse);
    store.dispose();
    reopened.dispose();
  });
  test(
    'Search by name, username and interests is accent insensitive',
    () async {
      final store = DemoFriendsStore();
      await store.load();
      expect(store.visible(0, 'joao').single.id, 'joao');
      expect(store.visible(0, 'marta.porai').single.id, 'marta');
      expect(store.visible(0, 'arquitetura').single.id, 'beatriz');
      expect(store.visible(2, 'arte').length, 2);
      expect(store.visible(1, 'gastronomia').single.id, 'ines');
      expect(store.visible(0, 'não existe'), isEmpty);
      store.dispose();
    },
  );
}
