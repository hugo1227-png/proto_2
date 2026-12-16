import 'package:flutter/material.dart';

import '../theme/gundua_theme.dart';

/// Static skeletons avoid layout shifts, fake content and animation churn.
class ContentSkeleton extends StatelessWidget {
  const ContentSkeleton({super.key, this.rows = 3, this.media = false});
  final int rows;
  final bool media;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'A carregar conteúdo',
    container: true,
    child: ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.all(GunduaTheme.spaceMd),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < rows; i++) ...[
              Container(
                padding: const EdgeInsets.all(GunduaTheme.spaceMd),
                decoration: BoxDecoration(
                  color: GunduaTheme.surface,
                  borderRadius: BorderRadius.circular(GunduaTheme.cardRadius),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          radius: 20,
                          backgroundColor: GunduaTheme.image,
                        ),
                        const SizedBox(width: GunduaTheme.spaceMd),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _line(.75),
                              const SizedBox(height: 8),
                              _line(.45),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (media) ...[
                      const SizedBox(height: GunduaTheme.spaceMd),
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: GunduaTheme.image,
                            borderRadius: BorderRadius.circular(
                              GunduaTheme.innerRadius,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (i != rows - 1) const SizedBox(height: GunduaTheme.spaceSm),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _line(double fraction) => FractionallySizedBox(
    widthFactor: fraction,
    child: Container(
      height: 10,
      decoration: BoxDecoration(
        color: GunduaTheme.image,
        borderRadius: BorderRadius.circular(5),
      ),
    ),
  );
}

class ContentRetry extends StatelessWidget {
  const ContentRetry({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(GunduaTheme.spaceLg),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: GunduaTheme.spaceMd),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Tentar novamente'),
        ),
      ],
    ),
  );
}
