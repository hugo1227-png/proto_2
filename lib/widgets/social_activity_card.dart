import 'package:flutter/material.dart';

import 'action_feedback.dart';

import '../screens/place_details_screen.dart';
import '../services/favorites_service.dart';
import '../services/place_service.dart';
import '../services/social_demo_data.dart';
import '../services/social_store.dart';
import '../theme/gundua_theme.dart';
import 'place_photo.dart';

/// Same avatar in suggestions, feed and profile. Photos appear when available.
class ExplorerAvatar extends StatelessWidget {
  const ExplorerAvatar({super.key, required this.explorer, this.radius = 23});

  final DemoExplorer explorer;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final url = explorer.photoUrl;
    return CircleAvatar(
      radius: radius,
      backgroundColor: GunduaTheme.sage,
      foregroundImage: url == null || url.isEmpty ? null : NetworkImage(url),
      onForegroundImageError: url == null || url.isEmpty ? null : (_, _) {},
      child: Text(
        explorer.initials,
        style: TextStyle(
          fontSize: radius * .56,
          color: GunduaTheme.forest,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Activity card reused in Friends and on the explorer's public profile.
class SocialActivityCard extends StatefulWidget {
  const SocialActivityCard({
    super.key,
    required this.activity,
    this.onOpenProfile,
    this.showAuthor = true,
    this.onSaved,
  });

  final DemoActivity activity;
  final VoidCallback? onOpenProfile;
  final bool showAuthor;
  final VoidCallback? onSaved;

  @override
  State<SocialActivityCard> createState() => _SocialActivityCardState();
}

class _SocialActivityCardState extends State<SocialActivityCard> {
  Future<String?>? _photo;
  bool _saving = false;
  bool _liking = false;

  @override
  void initState() {
    super.initState();
    _loadPhoto();
  }

  @override
  void didUpdateWidget(covariant SocialActivityCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activity.id != widget.activity.id) {
      _loadPhoto();
    }
  }

  void _loadPhoto() {
    final place = widget.activity.place;
    _photo = PlaceService().searchPlaceImage(
      '${place['name']}, ${place['location']}',
    );
  }

  Future<void> _savePlace() async {
    if (_saving) {
      return;
    }
    setState(() => _saving = true);
    try {
      await FavoritesService().addFavorite(widget.activity.place);
      if (!mounted) {
        return;
      }
      widget.onSaved?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lugar guardado nos favoritos.')),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível guardar o lugar.')),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _like() async {
    if (_liking) {
      return;
    }
    setState(() => _liking = true);
    try {
      await SocialStore.instance.toggleLike(widget.activity.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível atualizar.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _liking = false);
      }
    }
  }

  void _openPlace() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlaceDetailsScreen(place: widget.activity.place),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activity = widget.activity;
    final explorer = SocialDemoData.explorer(activity.explorerId);
    final place = activity.place;
    final liked = SocialStore.instance.isLiked(activity.id);
    const outerRadius = GunduaTheme.cardRadius;
    const inset = GunduaTheme.spaceMd;
    final innerRadius = GunduaTheme.nestedRadius(outerRadius, inset);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(inset),
      decoration: BoxDecoration(
        color: GunduaTheme.surface,
        borderRadius: BorderRadius.circular(outerRadius),
        border: Border.all(color: GunduaTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showAuthor) ...[
            InkWell(
              onTap: widget.onOpenProfile,
              borderRadius: BorderRadius.circular(12),
              child: Row(
                children: [
                  ExplorerAvatar(explorer: explorer, radius: 19),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          explorer.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: GunduaTheme.ink,
                          ),
                        ),
                        Text(
                          activity.action,
                          style: const TextStyle(
                            fontSize: 12,
                            color: GunduaTheme.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onOpenProfile != null)
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: GunduaTheme.muted,
                      size: 21,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ] else ...[
            Text(
              activity.action,
              style: const TextStyle(fontSize: 13, color: GunduaTheme.muted),
            ),
            const SizedBox(height: 10),
          ],
          Material(
            color: GunduaTheme.canvas,
            borderRadius: BorderRadius.circular(innerRadius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _openPlace,
              child: Row(
                children: [
                  SizedBox(
                    width: 108,
                    height: 105,
                    child: PlacePhoto(imageFuture: _photo),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${place['name']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: GunduaTheme.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${place['locality'] ?? place['location'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: GunduaTheme.muted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${place['category']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: GunduaTheme.forest,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (activity.rating != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.star_rounded,
                  color: GunduaTheme.accent,
                  size: 22,
                ),
                const SizedBox(width: 5),
                Text(
                  activity.rating!.toStringAsFixed(1),
                  style: const TextStyle(
                    fontSize: 17,
                    color: GunduaTheme.ink,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
          if (activity.comment != null) ...[
            const SizedBox(height: 7),
            Text(
              activity.comment!,
              style: const TextStyle(
                color: GunduaTheme.ink,
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: GunduaTheme.spaceSm,
            children: [
              AnimatedBuilder(
                animation: SocialStore.instance,
                builder: (context, _) => TextButton.icon(
                  onPressed: _liking ? null : _like,
                  icon: ActionFeedback(
                    active: SocialStore.instance.isLiked(activity.id),
                    busy: _liking,
                    size: 19,
                  ),
                  label: Text(liked ? 'Gostaste' : 'Gosto'),
                ),
              ),
              TextButton.icon(
                onPressed: _saving ? null : _savePlace,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.bookmark_border_rounded, size: 19),
                label: const Text('Guardar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
