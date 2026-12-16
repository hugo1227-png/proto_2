import 'dart:convert';

import 'package:flutter/material.dart';

import '../theme/gundua_theme.dart';

/// Displays a real place photo when available; never substitutes a fake image.
class PlacePhoto extends StatelessWidget {
  const PlacePhoto({super.key, this.url, this.imageFuture});
  final String? url;
  final Future<String?>? imageFuture;

  @override
  Widget build(BuildContext context) {
    if (url?.startsWith('data:image/') == true) {
      try {
        return Image.memory(
          base64Decode(url!.split(',').last),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const _UnavailablePhoto(),
        );
      } catch (_) {
        return const _UnavailablePhoto();
      }
    }
    if (url?.isNotEmpty == true) return _network(url!);
    if (imageFuture == null) return const _UnavailablePhoto();
    return FutureBuilder<String?>(
      future: imageFuture,
      builder: (context, snapshot) {
        final imageUrl = snapshot.data;
        if (imageUrl?.isNotEmpty == true) return _network(imageUrl!);
        return snapshot.connectionState == ConnectionState.waiting
            ? const ColoredBox(
                color: GunduaTheme.image,
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            : const _UnavailablePhoto();
      },
    );
  }

  Widget _network(String imageUrl) => Image.network(
    imageUrl,
    fit: BoxFit.cover,
    loadingBuilder: (context, child, progress) => progress == null
        ? child
        : const ColoredBox(
            color: GunduaTheme.image,
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
    errorBuilder: (context, error, stackTrace) => const _UnavailablePhoto(),
  );
}

class _UnavailablePhoto extends StatelessWidget {
  const _UnavailablePhoto();
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Fotografia indisponível',
    child: const ColoredBox(
      color: GunduaTheme.image,
      child: Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          size: 24,
          color: GunduaTheme.muted,
        ),
      ),
    ),
  );
}
