import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../widgets/content_state.dart';
import '../theme/gundua_theme.dart';

import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../services/gundua_api_client.dart';
import '../services/social_api_service.dart';
import '../widgets/real_social_widgets.dart';
import 'place_details_screen.dart';
import 'security_screen.dart';

Uint8List _safeImage(String value) {
  try {
    return base64Decode(value);
  } catch (_) {
    return Uint8List(0);
  }
}

// A share code is usable on any signed-in GUNDUA installation.
class SocialPostScreen extends StatefulWidget {
  const SocialPostScreen({
    super.key,
    required this.id,
    this.highlightCommentId,
  });
  final String id;
  final String? highlightCommentId;
  @override
  State<SocialPostScreen> createState() => _SocialPostScreenState();
}

class _SocialPostScreenState extends State<SocialPostScreen> {
  final _api = GunduaApiClient();
  final _comment = TextEditingController();
  String? _parent;
  bool _busy = false;
  String get _path =>
      '/community/experiences/${Uri.encodeComponent(widget.id)}';
  late Future<List<dynamic>> _data = _load();
  Future<dynamic> _focusedComment() async {
    final id = widget.highlightCommentId;
    if (id == null) return null;
    try {
      return await _api.get('$_path/comments/${Uri.encodeComponent(id)}');
    } catch (_) {
      return null;
    }
  }

  Future<List<dynamic>> _load() => Future.wait([
    _api.get('$_path/details'),
    _api.get('$_path/comments'),
    _focusedComment(),
  ]);
  void _reload() => setState(() => _data = _load());
  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _reload();
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() => _act(() async {
    if (_comment.text.trim().isEmpty) return;
    await _api.post('$_path/comments', {
      'body': _comment.text.trim(),
      'parentId': _parent,
    });
    if (mounted) {
      _comment.clear();
      setState(() => _parent = null);
    }
  });
  Future<void> _edit(Map post) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditSocialPostScreen(post: post)),
    );
    if (mounted && changed == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Publicação')),
    body: FutureBuilder<List<dynamic>>(
      future: _data,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const SingleChildScrollView(child: ContentSkeleton());
        }
        if (snap.hasError) {
          return Center(
            child: SocialRetry(error: snap.error, onRetry: _reload),
          );
        }
        final post = snap.data![0] as Map;
        final comments = (snap.data![1] as Map)['items'] as List;
        final focused = snap.data!.length > 2 ? (snap.data![2] as Map?) : null;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (focused != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.chat_bubble_outline),
                  title: Text(
                    '${focused['author']} · Comentário da notificação',
                  ),
                  subtitle: Text('${focused['body']}'),
                ),
              ),
            Text(
              '${(post['author'] as Map)['name']}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: GunduaTheme.spaceSm),
            Text(
              '${post['title']}',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: GunduaTheme.spaceSm),
            Text('${post['description']}'),
            if ((post['tags'] as List).isNotEmpty)
              Text(
                'Com ${(post['tags'] as List).map((t) => t['name']).join(', ')}',
              ),
            for (final encoded in post['images'] as List)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(GunduaTheme.cardRadius),
                  child: Image.memory(
                    _safeImage(encoded as String),
                    height: 300,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(GunduaTheme.spaceLg),
                      child: Text('Fotografia indisponível'),
                    ),
                  ),
                ),
              ),
            Wrap(
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PlaceDetailsScreen(
                        place: Map<String, dynamic>.from(post['place'] as Map),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.place_outlined),
                  label: const Text('Ver lugar'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final box = context.findRenderObject() as RenderBox?;
                    await SharePlus.instance.share(
                      ShareParams(
                        text:
                            '${post['title']} — GUNDUA\nCódigo da publicação: ${widget.id}\nAbre Amigos > Abrir publicação.',
                        sharePositionOrigin: box == null
                            ? null
                            : box.localToGlobal(Offset.zero) & box.size,
                      ),
                    );
                  },
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Partilhar'),
                ),
                if (post['isOwner'] != true)
                  TextButton.icon(
                    onPressed: () =>
                        reportContent(context, 'experience', widget.id),
                    icon: const Icon(Icons.flag_outlined),
                    label: const Text('Denunciar'),
                  ),
                if (post['isOwner'] == true)
                  TextButton.icon(
                    onPressed: () => _edit(post),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar'),
                  ),
              ],
            ),
            const Divider(),
            Text('Comentários', style: Theme.of(context).textTheme.titleLarge),
            if (comments.isEmpty) const Text('Ainda não há comentários.'),
            for (final c in comments.where((c) => c['parentId'] == null)) ...[
              _tile(c, false),
              for (final reply in comments.where(
                (r) => r['parentId'] == c['id'],
              ))
                _tile(reply, true),
            ],
            if (_parent != null)
              Row(
                children: [
                  const Expanded(child: Text('A responder a um comentário')),
                  IconButton(
                    onPressed: () => setState(() => _parent = null),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            TextField(
              controller: _comment,
              maxLength: 600,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Escrever comentário',
              ),
            ),
            FilledButton(
              onPressed: _busy ? null : _send,
              child: AnimatedSwitcher(
                duration: GunduaTheme.motion(context),
                child: Text(
                  _busy ? 'A publicar…' : 'Publicar comentário',
                  key: ValueKey(_busy),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
  Widget _tile(dynamic c, bool reply) => Padding(
    padding: EdgeInsets.only(left: reply ? 24 : 0),
    child: ListTile(
      tileColor: c['id'] == widget.highlightCommentId
          ? GunduaTheme.coralSoft
          : null,
      title: Text('${c['author']}'),
      subtitle: Text('${c['body']}'),
      trailing: Wrap(
        children: [
          if (!reply)
            IconButton(
              tooltip: 'Responder',
              onPressed: () => setState(() => _parent = c['id'] as String),
              icon: const Icon(Icons.reply),
            ),
          if (c['isOwner'] != true)
            IconButton(
              tooltip: 'Denunciar',
              onPressed: () =>
                  reportContent(context, 'comment', c['id'] as String),
              icon: const Icon(Icons.flag_outlined),
            ),
          if (c['isOwner'] == true)
            IconButton(
              tooltip: 'Eliminar comentário',
              onPressed: _busy
                  ? null
                  : () => _act(() async {
                      await _api.delete('$_path/comments/${c['id']}');
                    }),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
    ),
  );
}

class EditSocialPostScreen extends StatefulWidget {
  const EditSocialPostScreen({super.key, required this.post});
  final Map post;
  @override
  State<EditSocialPostScreen> createState() => _EditSocialPostScreenState();
}

class _EditSocialPostScreenState extends State<EditSocialPostScreen> {
  late final _title = TextEditingController(text: '${widget.post['title']}');
  late final _description = TextEditingController(
    text: '${widget.post['description']}',
  );
  late final _images = List<String>.from(widget.post['images'] as List);
  late final _tags = <String, String>{
    for (final t in widget.post['tags'] as List)
      (t['id'] as String): (t['name'] as String),
  };
  bool _busy = false, _tagsChanged = false, _imagesChanged = false;
  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final files = await ImagePicker().pickMultiImage(
        imageQuality: 60,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      final added = <String>[];
      for (final f in files.take(4 - _images.length)) {
        final b = await f.readAsBytes();
        if (b.length <= 700 * 1024) added.add(base64Encode(b));
      }
      if (mounted) {
        setState(() {
          _images.addAll(added);
          _imagesChanged = true;
        });
        if (added.length < files.length) {
          socialMessage(context, 'Máximo de quatro imagens, até 700 KB cada.');
        }
      }
    } catch (e) {
      if (mounted) {
        socialMessage(context, 'Não foi possível escolher fotografias.');
      }
    }
  }

  Future<void> _tag() async {
    try {
      final api = SocialApiService();
      final me = await api.profile(null);
      final people = await api.connections(me.user.id, followers: false);
      if (!mounted) return;
      final selected = await showDialog<SocialPerson>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Identificar amigo'),
          children: [
            for (final p in people)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, p),
                child: Text(p.name),
              ),
            if (people.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Ainda não segues ninguém.'),
              ),
          ],
        ),
      );
      if (mounted && selected != null) {
        setState(() {
          _tags[selected.id] = selected.name;
          _tagsChanged = true;
        });
      }
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await GunduaApiClient().patch(
        '/community/experiences/${widget.post['id']}',
        {
          'title': _title.text,
          'description': _description.text,
          if (_imagesChanged) 'images': _images,
          if (_tagsChanged) 'tagIds': _tags.keys.toList(),
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Editar publicação')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _title,
          maxLength: 160,
          decoration: const InputDecoration(labelText: 'Título'),
        ),
        TextField(
          controller: _description,
          maxLength: 2000,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Descrição'),
        ),
        Wrap(
          children: [
            for (var i = 0; i < _images.length; i++)
              Stack(
                children: [
                  Image.memory(
                    _safeImage(_images[i]),
                    width: 100,
                    height: 100,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
                  ),
                  Positioned(
                    right: 0,
                    child: IconButton(
                      onPressed: () => setState(() {
                        _images.removeAt(i);
                        _imagesChanged = true;
                      }),
                      icon: const Icon(Icons.cancel),
                    ),
                  ),
                ],
              ),
          ],
        ),
        OutlinedButton.icon(
          onPressed: _images.length >= 4 || _busy ? null : _pick,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: const Text('Adicionar fotografias'),
        ),
        Wrap(
          children: [
            for (final tag in _tags.entries)
              InputChip(
                label: Text(tag.value),
                onDeleted: () => setState(() {
                  _tags.remove(tag.key);
                  _tagsChanged = true;
                }),
              ),
          ],
        ),
        OutlinedButton.icon(
          onPressed: _tags.length >= 10 || _busy ? null : _tag,
          icon: const Icon(Icons.person_add_alt),
          label: const Text('Identificar amigo'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'A guardar…' : 'Guardar alterações'),
        ),
      ],
    ),
  );
}
