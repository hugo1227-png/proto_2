import 'package:flutter/material.dart';

import 'action_feedback.dart';

import '../models/place.dart';
import 'place_result_tile.dart';
import 'place_photo.dart';
import '../theme/gundua_theme.dart';

/// Cartão compacto para coleções editoriais; resultados de pesquisa usam
/// PlaceResultTile em lista vertical para melhor leitura dos dados.
class PlaceCarouselCard extends StatelessWidget {
  const PlaceCarouselCard({
    super.key,
    required this.place,
    required this.onTap,
    required this.onFavorite,
    required this.isFavorite,
    this.imageFuture,
    this.favoriteBusy = false,
  });

  final Place place;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final bool isFavorite;
  final bool favoriteBusy;
  final Future<String?>? imageFuture;

  @override
  Widget build(BuildContext context) {
    final distance = place.distanceMeters;
    final locality = place.locality?.isNotEmpty == true
        ? place.locality!
        : place.address;
    return Material(
      color: GunduaTheme.surface,
      borderRadius: BorderRadius.circular(GunduaTheme.cardRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PlacePhoto(url: place.imageUrl, imageFuture: imageFuture),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Material(
                      color: Colors.white.withValues(alpha: .93),
                      shape: const CircleBorder(),
                      child: IconButton(
                        iconSize: 20,
                        tooltip: isFavorite
                            ? 'Remover favorito'
                            : 'Guardar favorito',
                        onPressed: favoriteBusy ? null : onFavorite,
                        icon: ActionFeedback(
                          active: isFavorite,
                          busy: favoriteBusy,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(GunduaTheme.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: GunduaTheme.spaceXs),
                  Text(
                    PlaceResultTile.categoryName(place.category),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 3),
                  if (locality.isNotEmpty)
                    Text(
                      locality,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: GunduaTheme.muted,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (place.rating != null) ...[
                        const Icon(
                          Icons.star_rounded,
                          color: GunduaTheme.rating,
                          size: 15,
                        ),
                        Text(
                          place.rating!.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (distance != null)
                        Expanded(
                          child: Text(
                            distance < 1000
                                ? '${distance.round()} m'
                                : '${(distance / 1000).toStringAsFixed(1)} km',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              fontSize: 12,
                              color: GunduaTheme.muted,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
