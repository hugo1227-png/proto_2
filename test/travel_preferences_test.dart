import 'package:flutter_test/flutter_test.dart';
import 'package:proto_2/services/travel_preferences.dart';
import 'package:proto_2/services/social_api_service.dart';
import 'package:proto_2/services/notification_navigation.dart';
import 'package:proto_2/screens/social_post_screen.dart';
import 'package:proto_2/screens/real_user_profile_screen.dart';

void main() {
  test('Preferences preserve selections and exclude unknown values', () {
    final p = TravelPreferences({
      'interests': ['fotografia', 'fotografia', 'invalid'],
      'styles': ['slow'],
      'categories': ['museus'],
      'matching': true,
    });
    expect(p.choices['interests'], {'fotografia'});
    expect(p.toJson()['styles'], ['slow']);
    expect(p.matching, true);
  });
  test('70% affinity is symmetric and empty profiles do not match', () {
    final a = TravelPreferences({
      'interests': travelCatalog['interests']!.keys.take(10).toList(),
    });
    final b = TravelPreferences({
      'interests': travelCatalog['interests']!.keys.take(7).toList(),
    });
    expect(TravelPreferences.affinity(a, b), 70);
    expect(TravelPreferences.affinity(b, a), 70);
    expect(
      TravelPreferences.affinity(TravelPreferences(), TravelPreferences()),
      isNull,
    );
  });
  test('Notification routes target posts/comments or the correct actor', () {
    final comment = SocialNotification.fromJson({
      'id': 'n',
      'type': 'reply',
      'targetId': 'post',
      'subjectId': 'comment',
      'actor': {'id': 'actor', 'name': 'Ana'},
    });
    final post = notificationDestination(comment) as SocialPostScreen;
    expect(post.id, 'post');
    expect(post.highlightCommentId, 'comment');
    final friend = SocialNotification.fromJson({
      'id': 'n',
      'type': 'friend_request',
      'actor': {'id': 'actor', 'name': 'Ana'},
    });
    expect(
      (notificationDestination(friend) as RealUserProfileScreen).userId,
      'actor',
    );
  });
}
