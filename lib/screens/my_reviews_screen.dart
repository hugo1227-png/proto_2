import 'package:flutter/material.dart';

import '../theme/gundua_theme.dart';

import '../services/local_reviews_service.dart';
import 'place_details_screen.dart';

class MyReviewsScreen extends StatefulWidget {
  const MyReviewsScreen({super.key});

  @override
  State<MyReviewsScreen> createState() => _MyReviewsScreenState();
}

class _MyReviewsScreenState extends State<MyReviewsScreen> {
  final _service = LocalReviewsService();
  List<Map<String, dynamic>> _reviews = [];
  bool _loading = true;
  bool _failed = false;
  final _deleting = <String>{};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final reviews = await _service.getReviews();
      if (mounted) setState(() => _reviews = reviews);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> review) async {
    final place = review['place'];
    if (place is! Map) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            PlaceDetailsScreen(place: Map<String, dynamic>.from(place)),
      ),
    );
    await _refresh();
  }

  Future<void> _delete(String id) async {
    if (_deleting.contains(id)) return;
    setState(() => _deleting.add(id));
    try {
      await _service.delete(id);
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível eliminar a avaliação.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('As tuas avaliações')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
          ? Center(
              child: TextButton(
                onPressed: _refresh,
                child: const Text('Tentar novamente'),
              ),
            )
          : _reviews.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Ainda não escreveste avaliações. Abre um lugar e toca em “Avaliar este lugar”.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(18),
              itemCount: _reviews.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final review = _reviews[index];
                final place = review['place'];
                final name = place is Map
                    ? (place['name'] ?? 'Lugar').toString()
                    : 'Lugar';
                return ListTile(
                  onTap: () => _open(review),
                  title: Text(name),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '★ ${review['rating']}/5',
                        style: const TextStyle(
                          color: GunduaTheme.rating,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        (review['comment'] ?? '').toString(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  trailing: IconButton(
                    tooltip: 'Apagar avaliação',
                    icon:
                        _deleting.contains((review['placeId'] ?? '').toString())
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_outline),
                    onPressed:
                        _deleting.contains((review['placeId'] ?? '').toString())
                        ? null
                        : () => _delete((review['placeId'] ?? '').toString()),
                  ),
                );
              },
            ),
    );
  }
}
