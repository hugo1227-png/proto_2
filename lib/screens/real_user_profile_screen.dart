import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;

import '../widgets/content_state.dart';
import '../services/social_api_service.dart';
import '../services/api_page.dart';
import '../widgets/load_more_button.dart';
import '../services/gundua_api_client.dart';
import 'security_screen.dart';
import '../theme/gundua_theme.dart';
import '../widgets/real_social_widgets.dart';
import '../widgets/friendship_actions.dart';
import 'friendships_screen.dart';

class RealUserProfileScreen extends StatefulWidget {
  const RealUserProfileScreen({super.key, this.userId});
  final String? userId;
  @override
  State<RealUserProfileScreen> createState() => _RealUserProfileScreenState();
}

class _RealUserProfileScreenState extends State<RealUserProfileScreen> {
  final _api = SocialApiService();
  late Future<SocialProfile> _profile = _api.profile(widget.userId);
  Future<SocialMatch?>? _affinity;
  SocialPerson? _updated;
  bool _busy = false;
  int _friendRevision = 0;

  void _reload() => setState(() {
    _friendRevision++;
    _updated = null;
    _profile = _api.profile(widget.userId);
    _affinity = null;
  });

  Future<void> _more(SocialProfile current) async {
    final previous = _profile;
    final offset = current.page.nextOffset;
    if (offset == null) return;
    final next = await _api.profile(widget.userId, offset: offset);
    if (mounted && identical(previous, _profile)) {
      setState(() => _profile = SynchronousFuture(current.append(next)));
    }
  }

  Future<void> _follow(SocialPerson person) async {
    setState(() => _busy = true);
    try {
      final updated = await _api.setFollowing(person);
      if (mounted) setState(() => _updated = updated);
    } catch (error) {
      if (mounted) socialMessage(context, socialError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _block(SocialPerson person) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bloquear utilizador?'),
        content: Text('Deixarás de ver ${person.name} na área Amigos.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bloquear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await GunduaApiClient().put(
        '/security/blocks/${Uri.encodeComponent(person.id)}',
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePin(SocialActivity activity) async {
    setState(() => _busy = true);
    try {
      await _api.setPinned(activity.id, activity.pinnedAt == null);
      if (mounted) _reload();
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connections(SocialPerson person, bool followers) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            _ConnectionsScreen(person: person, followers: followers),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.userId == null ? 'A minha rede' : 'Perfil'),
      actions: [
        IconButton(
          onPressed: _busy ? null : _reload,
          icon: const Icon(Icons.refresh),
          tooltip: 'Atualizar',
        ),
      ],
    ),
    body: FutureBuilder<SocialProfile>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SingleChildScrollView(child: ContentSkeleton());
        }
        if (snapshot.hasError) {
          return Center(
            child: SocialRetry(error: snapshot.error, onRetry: _reload),
          );
        }
        final profile = snapshot.data!;
        final person = _updated ?? profile.user;
        return ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 40),
          children: [
            Center(child: SocialAvatar(person: person, radius: 52)),
            const SizedBox(height: 16),
            Text(
              person.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
            ),
            if (person.username.isNotEmpty)
              Text(
                '@${person.username}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: GunduaTheme.muted),
              ),
            if (person.bio.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(person.bio, textAlign: TextAlign.center),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                _stat(
                  'Seguidores',
                  person.followers,
                  () => _connections(person, true),
                ),
                _stat(
                  'A seguir',
                  person.following,
                  () => _connections(person, false),
                ),
                _stat('Avaliações', person.reviews),
                _stat('Experiências', person.experiences),
              ],
            ),
            const SizedBox(height: 20),
            if (!person.isSelf)
              FriendshipActions(
                key: ValueKey('${person.id}:$_friendRevision'),
                personId: person.id,
              ),
            if (person.isSelf)
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const FriendshipsScreen(),
                  ),
                ),
                icon: const Icon(Icons.people_outline),
                label: const Text('Gerir amizades'),
              ),
            const SizedBox(height: 8),
            if (!person.isSelf)
              FilledButton(
                onPressed: _busy ? null : () => _follow(person),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: person.isFollowing
                      ? GunduaTheme.sage
                      : GunduaTheme.accent,
                  foregroundColor: person.isFollowing
                      ? GunduaTheme.forest
                      : Colors.white,
                ),
                child: AnimatedSwitcher(
                  duration: GunduaTheme.motion(context),
                  child: _busy
                      ? const SizedBox(
                          key: ValueKey('busy'),
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          person.isFollowing ? 'A seguir' : 'Seguir',
                          key: ValueKey(person.isFollowing),
                        ),
                ),
              ),
            if (!person.isSelf)
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: _busy ? null : () => _block(person),
                    icon: const Icon(Icons.block),
                    label: const Text('Bloquear'),
                  ),
                  TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () => reportContent(context, 'user', person.id),
                    icon: const Icon(Icons.flag_outlined),
                    label: const Text('Denunciar'),
                  ),
                ],
              ),
            if (!person.isSelf)
              FutureBuilder<SocialMatch?>(
                future: _affinity ??= _api.affinity(person.id),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting ||
                      snapshot.hasError) {
                    return const SizedBox.shrink();
                  }
                  final match = snapshot.data;
                  if (match == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: GunduaTheme.spaceMd),
                    child: Text(
                      'Têm interesses em comum',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  );
                },
              ),
            const SizedBox(height: 28),
            if (profile.activities.any((item) => item.pinnedAt != null)) ...[
              const Text(
                'Publicações fixadas',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              for (final item in profile.activities.where(
                (item) => item.pinnedAt != null,
              ))
                RealActivityCard(
                  key: ValueKey(item.id),
                  activity: item,
                  onPostClosed: _reload,
                  onPin: person.isSelf && !_busy
                      ? () => _togglePin(item)
                      : null,
                ),
              const SizedBox(height: 20),
            ],
            const Text(
              'Atividade recente',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (profile.activities.isEmpty)
              const Text(
                'Ainda não há experiências nem avaliações publicadas.',
              ),
            for (final item in profile.activities.where(
              (item) => item.pinnedAt == null,
            ))
              RealActivityCard(
                key: ValueKey(item.id),
                activity: item,
                onPostClosed: _reload,
                onPin: person.isSelf && item.isExperience && !_busy
                    ? () => _togglePin(item)
                    : null,
              ),
            if (profile.page.nextOffset != null)
              LoadMoreButton(
                key: ValueKey(profile.page.nextOffset),
                onLoad: () => _more(profile),
              ),
          ],
        );
      },
    ),
  );

  Widget _stat(String label, int value, [VoidCallback? onTap]) => Expanded(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Text(
              '$value',
              style: GunduaTheme.tabularNumbers.copyWith(
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: GunduaTheme.muted),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ConnectionsScreen extends StatefulWidget {
  const _ConnectionsScreen({required this.person, required this.followers});
  final SocialPerson person;
  final bool followers;
  @override
  State<_ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<_ConnectionsScreen> {
  late Future<ApiPage<SocialPerson>> _people = _load();
  Future<ApiPage<SocialPerson>> _load() => SocialApiService().connectionsPage(
    widget.person.id,
    followers: widget.followers,
  );
  void _reload() => setState(() => _people = _load());

  Future<void> _more(ApiPage<SocialPerson> current) async {
    final previous = _people;
    final offset = current.nextOffset;
    if (offset == null) return;
    final next = await SocialApiService().connectionsPage(
      widget.person.id,
      followers: widget.followers,
      offset: offset,
    );
    if (mounted && identical(previous, _people)) {
      setState(
        () => _people = SynchronousFuture(
          current.append(next, (item) => item.id),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.followers ? 'Seguidores' : 'A seguir')),
    body: FutureBuilder<ApiPage<SocialPerson>>(
      future: _people,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SingleChildScrollView(child: ContentSkeleton());
        }
        if (snapshot.hasError) {
          return Center(
            child: SocialRetry(error: snapshot.error, onRetry: _reload),
          );
        }
        final people = snapshot.data!.items;
        if (people.isEmpty) {
          return const Center(child: Text('Ainda não há ligações.'));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final person in people)
              SocialPersonTile(
                person: person,
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => RealUserProfileScreen(userId: person.id),
                    ),
                  );
                  if (mounted) _reload();
                },
              ),
            if (snapshot.data!.nextOffset != null)
              LoadMoreButton(
                key: ValueKey(snapshot.data!.nextOffset),
                onLoad: () => _more(snapshot.data!),
              ),
          ],
        );
      },
    ),
  );
}
