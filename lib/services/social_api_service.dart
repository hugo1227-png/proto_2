import 'package:flutter/foundation.dart';

import 'gundua_api_client.dart';
import 'api_page.dart';

int _count(dynamic value) => (value as num?)?.toInt() ?? 0;
String _text(dynamic value) => value?.toString() ?? '';

class SocialPerson {
  SocialPerson.fromJson(Map data)
    : id = _text(data['id']),
      name = _text(data['name']),
      username = _text(data['username']),
      bio = _text(data['bio']),
      affinity = (data['affinity'] as num?)?.toInt(),
      avatar = _text(data['avatar']),
      followers = _count(data['followers']),
      following = _count(data['following']),
      reviews = _count(data['reviews']),
      experiences = _count(data['experiences']),
      isFollowing = data['isFollowing'] == true,
      isSelf = data['isSelf'] == true;

  final String id, name, username, bio, avatar;
  final int followers, following, reviews, experiences;
  final bool isFollowing, isSelf;
  final int? affinity;

  String get initials => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .take(2)
      .map((word) => word.substring(0, 1).toUpperCase())
      .join();
}

class SocialActivity {
  SocialActivity.fromJson(Map data)
    : id = _text(data['id']),
      type = _text(data['type']),
      author = SocialPerson.fromJson(data['author'] as Map),
      place = Map<String, dynamic>.from(data['place'] as Map),
      title = _text(data['title']),
      description = _text(data['description']),
      createdAt = DateTime.tryParse(_text(data['createdAt'])),
      pinnedAt = DateTime.tryParse(_text(data['pinnedAt'])),
      rating = (data['rating'] as num?)?.toInt(),
      likes = _count(data['likes']),
      liked = data['liked'] == true,
      hasImage = data['hasImage'] == true;

  final String id, type, title, description;
  final SocialPerson author;
  final Map<String, dynamic> place;
  final DateTime? createdAt, pinnedAt;
  final int? rating;
  final int likes;
  final bool liked, hasImage;
  bool get isExperience => type == 'experience';
}

class SocialProfile {
  SocialProfile.fromJson(Map data)
    : user = SocialPerson.fromJson(data['user'] as Map),
      page = ApiPage<SocialActivity>.fromJson(data, SocialActivity.fromJson);
  SocialProfile._(this.user, this.page);
  SocialProfile append(SocialProfile next) =>
      SocialProfile._(next.user, page.append(next.page, (item) => item.id));
  final SocialPerson user;
  final ApiPage<SocialActivity> page;
  List<SocialActivity> get activities => page.items;
}

class SocialMatch {
  SocialMatch.fromJson(Map data)
    : person = SocialPerson.fromJson(data),
      score = _count(data['score']),
      trials = _count(data['trials']),
      criteria = _count(data['criteria']);
  final SocialPerson person;
  final int score, trials, criteria;
}

class SocialNotification {
  SocialNotification.fromJson(Map data)
    : id = _text(data['id']),
      type = _text(data['type']),
      subjectId = _text(data['subjectId']),
      targetId = _text(data['targetId']),
      read = data['read'] == true,
      actor = SocialPerson.fromJson(data['actor'] as Map),
      createdAt = DateTime.tryParse(_text(data['createdAt']));
  final String id, type, subjectId, targetId;
  final bool read;
  final SocialPerson actor;
  final DateTime? createdAt;
  String get message => switch (type) {
    'follow' => '${actor.name} começou a seguir-te.',
    'like' => '${actor.name} gostou de uma experiência tua.',
    'friend_request' => '${actor.name} enviou-te um pedido de amizade.',
    'friend_accept' => '${actor.name} aceitou o teu pedido de amizade.',
    'comment' => '${actor.name} comentou a tua publicação.',
    'reply' => '${actor.name} respondeu a um comentário teu.',
    'mention' => '${actor.name} identificou-te numa publicação.',
    'match' =>
      'Talvez gostes de seguir ${actor.name}. Têm interesses em comum.',
    _ => '${actor.name} interagiu contigo.',
  };
}

class FriendshipEntry {
  FriendshipEntry.fromJson(Map data)
    : person = SocialPerson.fromJson(data),
      state = _text(data['friendship']);
  final SocialPerson person;
  final String state;
}

class SocialApiService {
  static final pinsChanged = ValueNotifier<int>(0);
  final _api = GunduaApiClient();

  Future<List<FriendshipEntry>> friendships() async {
    final result = await _api.get('/social/friends') as Map;
    return (result['items'] as List)
        .map((item) => FriendshipEntry.fromJson(item as Map))
        .toList();
  }

  Future<String> friendship(String id) async {
    final result =
        await _api.get('/social/friends/${Uri.encodeComponent(id)}') as Map;
    return _text(result['friendship']);
  }

  Future<String> friendAction(String id, String action) async {
    final result = await _api.put(
      '/social/friends/${Uri.encodeComponent(id)}/$action',
    ) as Map;
    return _text(result['friendship']);
  }

  Future<bool> matchingEnabled() async {
    final data = await _api.get('/social/matching/preferences') as Map;
    return data['enabled'] == true;
  }

  Future<bool> setMatching(bool enabled) async {
    final data = await _api.put('/social/matching/preferences', {
      'enabled': enabled,
    }) as Map;
    return data['enabled'] == true;
  }

  Future<List<SocialMatch>> matches() async {
    final data = await _api.get('/social/matching') as Map;
    return (data['items'] as List)
        .map((item) => SocialMatch.fromJson(item as Map))
        .toList();
  }

  Future<SocialMatch?> affinity(String id) async {
    final data =
        await _api.get('/social/matching/${Uri.encodeComponent(id)}') as Map;
    return data['match'] == null
        ? null
        : SocialMatch.fromJson(data['match'] as Map);
  }

  Future<int> unreadNotifications() async {
    final data = await _api.get('/social/notifications/unread') as Map;
    return _count(data['unread']);
  }

  Future<({ApiPage<SocialNotification> page, int unread})> notifications({
    int offset = 0,
  }) async {
    final data =
        await _api.get(pagePath('/social/notifications', offset)) as Map;
    return (
      page: ApiPage<SocialNotification>.fromJson(
        data,
        SocialNotification.fromJson,
      ),
      unread: _count(data['unread']),
    );
  }

  Future<SocialNotification> notification(String id) async =>
      SocialNotification.fromJson(
        await _api.get('/social/notifications/${Uri.encodeComponent(id)}')
            as Map,
      );
  Future<void> readNotification(String id) async {
    await _api.put('/social/notifications/${Uri.encodeComponent(id)}/read');
  }

  Future<void> readAllNotifications() async {
    await _api.put('/social/notifications/read-all');
  }

  Future<ApiPage<SocialPerson>> searchPage(
    String query, {
    int offset = 0,
  }) async {
    final result = await _api.get(
      pagePath('/social/users?q=${Uri.encodeQueryComponent(query)}', offset),
    ) as Map;
    return ApiPage<SocialPerson>.fromJson(result, SocialPerson.fromJson);
  }

  Future<List<SocialPerson>> search(String query) async =>
      (await searchPage(query)).items;

  Future<ApiPage<SocialPerson>> recommendationsPage({int offset = 0}) async {
    final result =
        await _api.get(pagePath('/social/recommendations', offset)) as Map;
    return ApiPage<SocialPerson>.fromJson(
      result,
      (item) => SocialPerson.fromJson({
        ...(item['person'] as Map),
        'affinity': item['score'],
      }),
    );
  }

  Future<List<SocialPerson>> recommendations() async =>
      (await recommendationsPage()).items;
  Future<void> dismissPerson(String id) async {
    await _api.put('/social/recommendations/${Uri.encodeComponent(id)}');
  }

  Future<void> setPinned(String id, bool pinned) async {
    final path = '/social/experiences/${Uri.encodeComponent(id)}/pin';
    if (pinned) {
      await _api.put(path);
    } else {
      await _api.delete(path);
    }
    pinsChanged.value++;
  }

  Future<ApiPage<SocialActivity>> feedPage({
    bool friendsOnly = false,
    int offset = 0,
  }) async {
    final result = await _api.get(
      pagePath(
        friendsOnly ? '/social/feed?scope=friends' : '/social/feed',
        offset,
      ),
    ) as Map;
    return ApiPage<SocialActivity>.fromJson(result, SocialActivity.fromJson);
  }

  Future<List<SocialActivity>> feed({bool friendsOnly = false}) async =>
      (await feedPage(friendsOnly: friendsOnly)).items;

  Future<SocialProfile> profile(String? id, {int offset = 0}) async =>
      SocialProfile.fromJson(
        await _api.get(
          pagePath(
            id == null
                ? '/social/me'
                : '/social/users/${Uri.encodeComponent(id)}',
            offset,
          ),
        ) as Map,
      );

  Future<SocialPerson> setFollowing(SocialPerson person) async {
    final path = '/social/users/${Uri.encodeComponent(person.id)}/follow';
    final result =
        (person.isFollowing ? await _api.delete(path) : await _api.put(path))
            as Map;
    return SocialPerson.fromJson(result['user'] as Map);
  }

  Future<ApiPage<SocialPerson>> connectionsPage(
    String id, {
    required bool followers,
    int offset = 0,
  }) async {
    final suffix = followers ? 'followers' : 'following';
    final result = await _api.get(
      pagePath('/social/users/${Uri.encodeComponent(id)}/$suffix', offset),
    ) as Map;
    return ApiPage<SocialPerson>.fromJson(result, SocialPerson.fromJson);
  }

  // Existing invitation/tag selectors still obtain their original first 100 entries.
  Future<List<SocialPerson>> connections(
    String id, {
    required bool followers,
  }) async {
    final suffix = followers ? 'followers' : 'following';
    final result = await _api.get(
      pagePath(
        '/social/users/${Uri.encodeComponent(id)}/$suffix',
        0,
        limit: 100,
      ),
    ) as Map;
    return _people(result);
  }

  Future<({int count, bool liked})> setLike(String id, bool liked) async {
    final path = '/social/experiences/${Uri.encodeComponent(id)}/like';
    final result =
        (liked ? await _api.put(path) : await _api.delete(path)) as Map;
    return (count: _count(result['likes']), liked: result['liked'] == true);
  }

  Future<String> experienceImage(String id) async {
    final result = await _api.get(
      '/social/experiences/${Uri.encodeComponent(id)}/image',
    ) as Map;
    return _text(result['imageBase64']);
  }

  List<SocialPerson> _people(Map data) => (data['items'] as List)
      .map((item) => SocialPerson.fromJson(item as Map))
      .toList();
}
