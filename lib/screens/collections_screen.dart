import 'package:flutter/material.dart';

import '../theme/gundua_theme.dart';
import '../services/gundua_api_client.dart';
import '../services/favorites_service.dart';
import '../services/social_api_service.dart';
import '../widgets/real_social_widgets.dart';
import 'place_details_screen.dart';

const _labels = {
  'private': 'Privada',
  'public': 'Pública',
  'collaborative': 'Colaborativa',
};
Future<Map<String, dynamic>?> _collectionForm(
  BuildContext context, {
  Map? initial,
}) async {
  String title = initial?['title']?.toString() ?? '',
      visibility = initial?['visibility']?.toString() ?? 'private';
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text(initial == null ? 'Nova coleção' : 'Editar coleção'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: title,
              maxLength: 100,
              onChanged: (v) => update(() => title = v),
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            DropdownButton<String>(
              value: visibility,
              isExpanded: true,
              items: _labels.entries
                  .map(
                    (e) => DropdownMenuItem(value: e.key, child: Text(e.value)),
                  )
                  .toList(),
              onChanged: (v) => update(() => visibility = v!),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: title.trim().isEmpty
                ? null
                : () => Navigator.pop(ctx, {
                    'title': title.trim(),
                    'visibility': visibility,
                  }),
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
}

class CollectionsScreen extends StatefulWidget {
  const CollectionsScreen({super.key});
  @override
  State<CollectionsScreen> createState() => _CollectionsScreenState();
}

class _CollectionsScreenState extends State<CollectionsScreen> {
  final _api = GunduaApiClient();
  late Future<dynamic> _data = _api.get('/collections');
  bool _creating = false;
  void _reload() => setState(() => _data = _api.get('/collections'));
  Future<void> _create() async {
    if (_creating) return;
    final form = await _collectionForm(context);
    if (form == null || !mounted) return;
    setState(() => _creating = true);
    try {
      await _api.post('/collections', form);
      if (mounted) _reload();
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Coleções')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _creating ? null : _create,
      icon: _creating
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.add),
      label: Text(_creating ? 'A criar…' : 'Criar coleção'),
    ),
    body: FutureBuilder<dynamic>(
      future: _data,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: SocialRetry(error: snap.error, onRetry: _reload),
          );
        }
        final items = (snap.data as Map)['items'] as List;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            if (items.isEmpty)
              const Text('Cria coleções à tua maneira.'),
            for (final c in items)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.collections_bookmark_outlined),
                  title: Text('${c['title']}'),
                  subtitle: Text(
                    '${_labels[c['visibility']]}${c['isOwner'] == true ? ' · Minha coleção' : ''}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            CollectionDetailsScreen(id: c['id'] as String),
                      ),
                    );
                    if (mounted) _reload();
                  },
                ),
              ),
          ],
        );
      },
    ),
  );
}

class CollectionDetailsScreen extends StatefulWidget {
  const CollectionDetailsScreen({super.key, required this.id});
  final String id;
  @override
  State<CollectionDetailsScreen> createState() =>
      _CollectionDetailsScreenState();
}

class _CollectionDetailsScreenState extends State<CollectionDetailsScreen> {
  final _api = GunduaApiClient();
  String get _path => '/collections/${Uri.encodeComponent(widget.id)}';
  late Future<dynamic> _data = _api.get(_path);
  bool _busy = false;
  void _reload() => setState(() => _data = _api.get(_path));
  Future<void> _act(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
      if (mounted) _reload();
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    try {
      final favorites = await FavoritesService().getFavorites();
      if (!mounted) return;
      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Escolher dos favoritos'),
          children: [
            if (favorites.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Guarda primeiro um lugar nos favoritos.'),
              ),
            for (final p in favorites)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, p),
                child: Text('${p['name']}'),
              ),
          ],
        ),
      );
      if (selected != null && mounted) {
        await _act(() async {
          await _api.post('$_path/places', {'place': selected});
        });
      }
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    }
  }

  Future<void> _invite() async {
    try {
      final api = SocialApiService();
      final me = await api.profile(null);
      final people = await api.connections(me.user.id, followers: false);
      if (!mounted) return;
      final p = await showDialog<SocialPerson>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Adicionar colaborador'),
          children: [
            if (people.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Segue alguém primeiro.'),
              ),
            for (final person in people)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, person),
                child: Text(person.name),
              ),
          ],
        ),
      );
      if (p != null && mounted) {
        await _act(() async {
          await _api.put('$_path/members/${p.id}');
        });
      }
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Coleção')),
    body: FutureBuilder<dynamic>(
      future: _data,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: SocialRetry(error: snap.error, onRetry: _reload),
          );
        }
        final c = snap.data as Map;
        final items = c['items'] as List;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${c['title']}',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text(
              '${_labels[c['visibility']]} · ${items.length} lugares',
              style: GunduaTheme.tabularNumbers.copyWith(
                color: GunduaTheme.muted,
              ),
            ),
            const SizedBox(height: GunduaTheme.spaceLg),
            if (_busy) const LinearProgressIndicator(minHeight: 3),
            Wrap(
              spacing: GunduaTheme.spaceSm,
              runSpacing: GunduaTheme.spaceSm,
              children: [
                if (c['canEdit'] == true)
                  FilledButton.icon(
                    onPressed: _busy ? null : _add,
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar favorito'),
                  ),
                if (c['isOwner'] == true) ...[
                  TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            final form = await _collectionForm(
                              context,
                              initial: c,
                            );
                            if (form != null && mounted) {
                              await _act(() async {
                                await _api.patch(_path, form);
                              });
                            }
                          },
                    icon: const Icon(Icons.edit),
                    label: const Text('Editar'),
                  ),
                  TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Eliminar coleção?'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancelar'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Eliminar'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true && mounted) {
                              try {
                                await _api.delete(_path);
                                if (mounted) Navigator.pop(this.context);
                              } catch (e) {
                                if (mounted) {
                                  socialMessage(this.context, socialError(e));
                                }
                              }
                            }
                          },
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Eliminar'),
                  ),
                  if (c['visibility'] == 'collaborative')
                    TextButton.icon(
                      onPressed: _busy ? null : _invite,
                      icon: const Icon(Icons.person_add_alt),
                      label: const Text('Adicionar colaborador'),
                    ),
                ],
              ],
            ),
            if (c['isOwner'] == true && c['visibility'] == 'collaborative') ...[
              const Text('Colaboradores'),
              for (final m in c['members'] as List)
                ListTile(
                  title: Text('${m['name']}'),
                  trailing: IconButton(
                    onPressed: _busy
                        ? null
                        : () => _act(() async {
                            await _api.delete('$_path/members/${m['id']}');
                          }),
                    icon: const Icon(Icons.person_remove_outlined),
                  ),
                ),
            ],
            const Divider(),
            if (items.isEmpty)
              const Text('Ainda não há lugares nesta coleção.'),
            for (final p in items)
              Card(
                child: ListTile(
                  title: Text('${p['name']}'),
                  subtitle: Text('${p['location'] ?? ''}'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PlaceDetailsScreen(
                        place: Map<String, dynamic>.from(p as Map),
                      ),
                    ),
                  ),
                  trailing: c['canEdit'] == true
                      ? IconButton(
                          onPressed: _busy
                              ? null
                              : () => _act(() async {
                                  await _api.delete(
                                    '$_path/places/${Uri.encodeComponent(p['gunduaId'] as String)}',
                                  );
                                }),
                          icon: const Icon(Icons.remove_circle_outline),
                        )
                      : null,
                ),
              ),
          ],
        );
      },
    ),
  );
}
