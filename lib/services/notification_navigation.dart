import 'package:flutter/material.dart';

import 'gundua_api_client.dart';
import 'social_api_service.dart';
import '../screens/real_user_profile_screen.dart';
import '../screens/social_post_screen.dart';

Widget notificationDestination(SocialNotification item) {
  if (['like', 'comment', 'reply', 'mention'].contains(item.type)) {
    final post = item.targetId.isNotEmpty ? item.targetId : item.subjectId;
    if (post.isNotEmpty) {
      return SocialPostScreen(
        id: post,
        highlightCommentId: ['comment', 'reply'].contains(item.type)
            ? item.subjectId
            : null,
      );
    }
  }
  return RealUserProfileScreen(userId: item.actor.id);
}

Future<void> openNotificationId(BuildContext context, String id) async {
  if (!RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(id)) return;
  final api = GunduaApiClient();
  try {
    if (!await api.hasSession) return;
    final item = SocialNotification.fromJson(
      await api.get('/social/notifications/$id') as Map,
    );
    await api.put('/social/notifications/$id/read');
    if (context.mounted) {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(builder: (_) => notificationDestination(item)),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Esta notificação já não está disponível.'),
        ),
      );
    }
  }
}
