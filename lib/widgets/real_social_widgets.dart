import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/user_message.dart';
import 'content_state.dart';
import 'action_feedback.dart';

import '../screens/place_details_screen.dart';
import '../screens/social_post_screen.dart';
import '../services/favorites_service.dart';
import '../services/social_api_service.dart';
import '../theme/gundua_theme.dart';

String socialError(Object? error) => UserMessage.error(error);

void socialMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Uint8List? _decode(String value) {
  if (value.isEmpty) return null;
  try {
    return base64Decode(value);
  } catch (_) {
    return null;
  }
}

class SocialAvatar extends StatelessWidget {
  const SocialAvatar({super.key, required this.person, this.radius = 24});
  final SocialPerson person;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final image = _decode(person.avatar);
    return CircleAvatar(
      radius: radius,
      backgroundColor: GunduaTheme.sage,
      foregroundImage: image == null ? null : MemoryImage(image),
      onForegroundImageError: image == null ? null : (_, _) {},
      child: Text(
        person.initials,
        style: TextStyle(
          color: GunduaTheme.forest,
          fontSize: radius * .62,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class SocialRetry extends StatelessWidget {
  const SocialRetry({super.key, required this.error, required this.onRetry});
  final Object? error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) =>
      ContentRetry(message: socialError(error), onRetry: onRetry);
}

class SocialPersonTile extends StatelessWidget {
  const SocialPersonTile({
    super.key,
    required this.person,
    required this.onTap,
    this.onFollow,
    this.followBusy = false,
  });
  final SocialPerson person;
  final VoidCallback onTap;
  final VoidCallback? onFollow;
  final bool followBusy;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: GunduaTheme.spaceSm),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final canFollow = onFollow != null && !person.isFollowing;
        final stackAction = canFollow && constraints.maxWidth < 315;
        final action = AnimatedSwitcher(
          duration: GunduaTheme.motion(context),
          child: canFollow
              ? FilledButton(
                  key: const ValueKey('follow'),
                  onPressed: followBusy ? null : onFollow,
                  child: AnimatedSwitcher(
                    duration: GunduaTheme.motion(context),
                    child: followBusy
                        ? const SizedBox.square(
                            key: ValueKey('pending'),
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Seguir', key: ValueKey('ready')),
                  ),
                )
              : Icon(
                  person.isFollowing
                      ? Icons.check_circle_outline
                      : Icons.chevron_right_rounded,
                  key: ValueKey(person.isFollowing),
                  semanticLabel: person.isFollowing
                      ? 'A seguir'
                      : 'Abrir perfil',
                  color: person.isFollowing
                      ? GunduaTheme.forest
                      : GunduaTheme.muted,
                ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              onTap: onTap,
              leading: SocialAvatar(person: person),
              title: Text(
                person.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subtitle: Text(
                person.affinity != null
                    ? (person.username.isEmpty
                          ? 'Interesses em comum'
                          : '@${person.username}\nInteresses em comum')
                    : (person.username.isEmpty
                          ? '${person.followers} seguidores'
                          : '@${person.username} · ${person.followers} seguidores'),
                style: Theme.of(context).textTheme.bodySmall
                    ?.merge(GunduaTheme.tabularNumbers),
              ),
              isThreeLine:
                  person.affinity != null && person.username.isNotEmpty,
              trailing: stackAction ? null : action,
            ),
            if (stackAction)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  GunduaTheme.spaceLg,
                  0,
                  GunduaTheme.spaceLg,
                  GunduaTheme.spaceMd,
                ),
                child: action,
              ),
          ],
        );
      },
    ),
  );
}

class RealActivityCard extends StatefulWidget {
  const RealActivityCard({
    super.key,
    required this.activity,
    this.onOpenProfile,
    this.onPostClosed,
    this.onPin,
  });
  final SocialActivity activity;
  final VoidCallback? onOpenProfile, onPostClosed, onPin;
  @override
  State<RealActivityCard> createState() => _RealActivityCardState();
}

class _RealActivityCardState extends State<RealActivityCard> {
  late bool _liked = widget.activity.liked;
  late int _likes = widget.activity.likes;
  bool _busy = false, _saving = false;
  Future<String>? _photo;

  @override
  void didUpdateWidget(covariant RealActivityCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activity.id != widget.activity.id) _photo = null;
    if (!_busy && oldWidget.activity != widget.activity) {
      _liked = widget.activity.liked;
      _likes = widget.activity.likes;
    }
  }

  Future<void> _toggleLike() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await SocialApiService().setLike(
        widget.activity.id,
        !_liked,
      );
      if (mounted) {
        setState(() {
          _liked = result.liked;
          _likes = result.count;
        });
      }
    } catch (error) {
      if (mounted) socialMessage(context, socialError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await FavoritesService().addFavorite(widget.activity.place);
      if (mounted) socialMessage(context, 'Lugar guardado nos favoritos.');
    } catch (error) {
      if (mounted) socialMessage(context, socialError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activity = widget.activity;
    final date = activity.createdAt;
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(GunduaTheme.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              onTap: widget.onOpenProfile,
              leading: SocialAvatar(person: activity.author, radius: 20),
              title: Text(
                activity.author.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                activity.isExperience
                    ? 'Partilhou uma experiência'
                    : activity.type == 'place'
                    ? 'Adicionou um lugar'
                    : 'Avaliou um lugar',
              ),
              trailing: date == null
                  ? null
                  : Text(
                      '${date.day}/${date.month}/${date.year}',
                      style: GunduaTheme.tabularNumbers.copyWith(fontSize: 11),
                    ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.place_outlined,
                color: GunduaTheme.accent,
              ),
              title: Text(
                '${activity.place['name'] ?? 'Lugar'}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${activity.place['categoryLabel'] ?? activity.place['category'] ?? ''}',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PlaceDetailsScreen(place: activity.place),
                ),
              ),
            ),
            if (activity.rating != null)
              Text(
                '★ ${activity.rating}/5',
                style: GunduaTheme.tabularNumbers.copyWith(
                  color: GunduaTheme.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            if (activity.title.isNotEmpty)
              Text(
                activity.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            if (activity.description.trim().isNotEmpty) ...[
              const SizedBox(height: GunduaTheme.spaceSm),
              Text(activity.description),
            ],
            if (activity.hasImage) ...[
              if (_photo == null)
                TextButton.icon(
                  onPressed: () => setState(
                    () => _photo = SocialApiService().experienceImage(
                      activity.id,
                    ),
                  ),
                  icon: const Icon(Icons.photo_outlined),
                  label: const Text('Ver fotografia'),
                )
              else
                FutureBuilder<String>(
                  future: _photo,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final bytes = _decode(snapshot.data ?? '');
                    if (bytes == null) {
                      return TextButton(
                        onPressed: () => setState(() => _photo = null),
                        child: const Text(
                          'Fotografia indisponível · Tentar novamente',
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          GunduaTheme.nestedRadius(
                            GunduaTheme.cardRadius,
                            GunduaTheme.spaceMd,
                          ),
                        ),
                        child: Image.memory(
                          bytes,
                          width: double.infinity,
                          height: 260,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Text('Fotografia indisponível'),
                        ),
                      ),
                    );
                  },
                ),
            ],
            Wrap(
              spacing: 8,
              children: [
                if (widget.onPin != null)
                  TextButton.icon(
                    onPressed: widget.onPin,
                    icon: const Icon(Icons.push_pin_outlined),
                    label: Text(
                      activity.pinnedAt == null
                          ? 'Fixar no perfil'
                          : 'Desafixar',
                    ),
                  ),
                if (activity.isExperience)
                  TextButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SocialPostScreen(id: activity.id),
                        ),
                      );
                      if (mounted) widget.onPostClosed?.call();
                    },
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Comentários'),
                  ),
                if (activity.isExperience)
                  TextButton.icon(
                    onPressed: _busy ? null : _toggleLike,
                    icon: ActionFeedback(active: _liked, busy: _busy, size: 20),
                    label: Text(
                      '${_liked ? 'Gostaste' : 'Gosto'} · $_likes',
                      style: GunduaTheme.tabularNumbers,
                    ),
                  ),
                TextButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bookmark_border_rounded),
                  label: const Text('Guardar lugar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
