import 'package:flutter_test/flutter_test.dart';
import 'package:proto_2/services/social_api_service.dart';

void main() {
  test('reads real profile counts and follow state', () {
    final person = SocialPerson.fromJson({
      'id': 'user-a',
      'name': 'Ana Silva',
      'followers': 2,
      'following': 3,
      'reviews': 4,
      'experiences': 5,
      'isFollowing': true,
      'isSelf': false,
    });
    expect(person.initials, 'AS');
    expect(person.followers, 2);
    expect(person.following, 3);
    expect(person.reviews, 4);
    expect(person.experiences, 5);
    expect(person.isFollowing, isTrue);
    expect(person.isSelf, isFalse);
  });

  test('distinguishes experiences with likes from reviews', () {
    final experience = SocialActivity.fromJson({
      'id': 'experience-a',
      'type': 'experience',
      'author': {'id': 'user-a', 'name': 'Ana Silva'},
      'place': {'name': 'Estufa Fria'},
      'title': 'Uma visita',
      'description': 'Gostei',
      'likes': 1,
      'liked': true,
      'hasImage': true,
    });
    final review = SocialActivity.fromJson({
      'id': 'review-a',
      'type': 'review',
      'author': {'id': 'user-a', 'name': 'Ana Silva'},
      'place': {'name': 'Estufa Fria'},
      'rating': 4,
      'description': 'Recomendo',
    });
    expect(experience.isExperience, isTrue);
    expect(experience.likes, 1);
    expect(experience.liked, isTrue);
    expect(experience.hasImage, isTrue);
    expect(review.isExperience, isFalse);
    expect(review.rating, 4);
  });
  test('reads affinity and persistent notification models', () {
    final match = SocialMatch.fromJson({
      'id': 'user-b',
      'name': 'Bruno',
      'score': 73,
      'trials': 1000,
      'criteria': 4,
    });
    expect(match.score, 73);
    expect(match.trials, 1000);
    expect(match.criteria, 4);
    final item = SocialNotification.fromJson({
      'id': 'n1',
      'type': 'follow',
      'actor': {'id': 'user-b', 'name': 'Bruno'},
      'read': false,
    });
    expect(item.read, isFalse);
    expect(item.message, 'Bruno começou a seguir-te.');
  });
  test('recommendations use natural follow suggestions', () {
    final item = SocialNotification.fromJson({
      'id': 'n2',
      'type': 'match',
      'actor': {'id': 'user-b', 'name': 'Bruno'},
      'read': false,
    });
    expect(
      item.message,
      'Talvez gostes de seguir Bruno. Têm interesses em comum.',
    );
    expect(item.message, isNot(contains('afinidade')));
  });
  test('reads real friendship state independently of follow state', () {
    final entry = FriendshipEntry.fromJson({
      'id': 'user-b',
      'name': 'Bruno',
      'friendship': 'incoming',
    });
    expect(entry.person.name, 'Bruno');
    expect(entry.state, 'incoming');
    expect(entry.person.isFollowing, isFalse);
  });
  test('reads pinned publication and community place activity', () {
    final common = {
      'author': {'id': 'a', 'name': 'Ana'},
      'place': {'name': 'Jardim'},
    };
    final pinned = SocialActivity.fromJson({
      ...common,
      'id': 'p',
      'type': 'experience',
      'pinnedAt': '2026-12-13T10:00:00Z',
    });
    expect(pinned.pinnedAt, isNotNull);
    final place = SocialActivity.fromJson({
      ...common,
      'id': 'q',
      'type': 'place',
    });
    expect(place.isExperience, isFalse);
    expect(place.pinnedAt, isNull);
    expect(place.type, 'place');
  });
}
