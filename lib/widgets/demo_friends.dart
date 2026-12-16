import 'dart:async';

import 'package:flutter/material.dart';

import 'action_feedback.dart';
import 'add_place_action.dart';
import '../services/demo_friends_store.dart';
import '../theme/gundua_theme.dart';
import '../screens/place_details_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/experiences_screen.dart';

/// Gates the illustrative experience behind the explicit demo build flag and
/// authenticated demo account. Other accounts retain the real social UI.
class DemoAccess extends StatefulWidget {
  const DemoAccess({super.key, required this.demo, required this.regular});
  final Widget demo, regular;
  @override
  State<DemoAccess> createState() => _DemoAccessState();
}

class _DemoAccessState extends State<DemoAccess> {
  late final Future<bool> _allowed = isDemoAccount();
  @override
  Widget build(BuildContext context) {
    if (!demoMode) return widget.regular;
    return FutureBuilder<bool>(
      future: _allowed,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          );
        }
        return snapshot.data == true ? widget.demo : widget.regular;
      },
    );
  }
}

void _message(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
}

Future<void> _change(
  BuildContext context,
  DemoFriendsStore store,
  DemoPerson person,
  Friendship next,
) async {
  final old = store.status(person.id);
  if (old == Friendship.friend && next == Friendship.suggestion) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover amigo?'),
        content: Text(
          '${person.name} deixará de aparecer na tua lista de amigos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
  }
  if (!store.change(person.id, next) || !context.mounted) return;
  final message = switch (next) {
    Friendship.friend => '${person.name} faz agora parte dos teus amigos.',
    Friendship.outgoing => 'Pedido enviado a ${person.name}.',
    Friendship.dismissed => 'Pedido recusado.',
    Friendship.suggestion =>
      old == Friendship.outgoing ? 'Pedido cancelado.' : 'Amigo removido.',
    Friendship.incoming => 'Novo pedido.',
  };
  _message(context, message);
}

Future<void> _openProfile(
  BuildContext context,
  DemoPerson person,
  DemoFriendsStore store,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => DemoProfilePage(person: person, store: store),
  ),
);

class DemoAvatar extends StatelessWidget {
  const DemoAvatar({super.key, required this.person, this.size = 56});
  final DemoPerson person;
  final double size;
  @override
  Widget build(BuildContext context) => ClipOval(
    child: Image.asset(
      person.avatar,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        width: size,
        height: size,
        color: GunduaTheme.sage,
        alignment: Alignment.center,
        child: Text(
          person.name.split(' ').take(2).map((w) => w[0]).join(),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    ),
  );
}

class DemoFriendsFeed extends StatefulWidget {
  const DemoFriendsFeed({super.key, this.store});
  final DemoFriendsStore? store;
  @override
  State<DemoFriendsFeed> createState() => _DemoFriendsFeedState();
}

class _DemoFriendsFeedState extends State<DemoFriendsFeed> {
  late final DemoFriendsStore _store =
      widget.store ?? DemoFriendsStore.instance;
  final _search = TextEditingController();
  int _tab = 0;
  bool _preloaded = false;
  @override
  void initState() {
    super.initState();
    unawaited(_store.load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_preloaded) {
      _preloaded = true;
      for (final p in [DemoNetwork.me, ...DemoNetwork.people]) {
        unawaited(precacheImage(AssetImage(p.avatar), context));
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Repor a demonstração?'),
        content: const Text(
          'Os amigos, pedidos e gostos de teste voltam ao estado inicial. As contas reais não são alteradas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Repor'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _store.reset();
    setState(() {
      _tab = 0;
      _search.clear();
    });
    _message(context, 'Demonstração reposta.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      if (!_store.ready) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ),
        );
      }
      final people = _store.visible(_tab, _search.text);
      final pending = _store.count(Friendship.incoming);
      final friends = _store.count(Friendship.friend);
      final discover =
          _store.count(Friendship.suggestion) +
          _store.count(Friendship.outgoing);
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'A tua comunidade',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$friends amigos · $pending pedidos por responder',
                            style: GunduaTheme.tabularNumbers.copyWith(
                              color: GunduaTheme.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _reset,
                      tooltip: 'Repor dados de demonstração',
                      icon: const Icon(Icons.restart_alt),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(26),
                      onTap: () =>
                          _openProfile(context, DemoNetwork.me, _store),
                      child: DemoAvatar(person: DemoNetwork.me, size: 44),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Pesquisar nome ou interesse',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpar pesquisa',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(_search.clear),
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: GunduaTheme.line),
                  ),
                  child: Row(
                    children: [
                      _tabButton(0, 'Todos os amigos', friends),
                      _tabButton(1, 'Pedidos pendentes', pending),
                      _tabButton(2, 'Sugestões / Descobrir', discover),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  [
                    'Os teus amigos',
                    'Pedidos recebidos',
                    'Descobrir exploradores',
                  ][_tab],
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                if (people.isEmpty) _empty(context),
                for (final person in people)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _PersonCard(
                      key: ValueKey(person.id),
                      person: person,
                      store: _store,
                    ),
                  ),
                if (_tab == 0 &&
                    _search.text.trim().isEmpty &&
                    friends > 0) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Descobertas dos teus amigos',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  for (final person in DemoNetwork.people.where(
                    (p) => _store.status(p.id) == Friendship.friend,
                  ))
                    _PostCard(
                      person: person,
                      post: person.posts.first,
                      store: _store,
                      showAuthor: true,
                    ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Modo de demonstração · perfis fictícios',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _tabButton(int index, String label, int count) {
    final selected = _tab == index;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? GunduaTheme.coralSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _tab = index),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 3),
              child: Column(
                children: [
                  Text(
                    '$count',
                    style: GunduaTheme.tabularNumbers.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: index == 1 && count > 0
                          ? GunduaTheme.accent
                          : GunduaTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      color: selected
                          ? GunduaTheme.accent
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(22),
      child: Center(
        child: Column(
          children: [
            Icon(
              _search.text.isNotEmpty ? Icons.search_off : Icons.people_outline,
              size: 36,
              color: GunduaTheme.muted,
            ),
            const SizedBox(height: 8),
            Text(
              _search.text.isNotEmpty
                  ? 'Nenhum resultado para esta pesquisa.'
                  : [
                      'Ainda não tens amigos.',
                      'Não tens pedidos pendentes.',
                      'Não há mais sugestões.',
                    ][_tab],
              textAlign: TextAlign.center,
            ),
            if (_search.text.isNotEmpty)
              TextButton(
                onPressed: () => setState(_search.clear),
                child: const Text('Limpar pesquisa'),
              ),
          ],
        ),
      ),
    ),
  );
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({super.key, required this.person, required this.store});
  final DemoPerson person;
  final DemoFriendsStore store;
  @override
  Widget build(BuildContext context) {
    final status = store.status(person.id);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(GunduaTheme.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => _openProfile(context, person, store),
              borderRadius: BorderRadius.circular(
                GunduaTheme.nestedRadius(
                  GunduaTheme.cardRadius,
                  GunduaTheme.spaceLg,
                ),
              ),
              child: Row(
                children: [
                  DemoAvatar(person: person, size: 72),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          person.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '@${person.handle}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (person.mutual > 0)
                          Text(
                            '${person.mutual} ${person.mutual == 1 ? 'amigo' : 'amigos'} em comum',
                            style: GunduaTheme.tabularNumbers.copyWith(
                              color: GunduaTheme.muted,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            _Tags(person.tags),
            const SizedBox(height: 8),
            AnimatedSwitcher(
              duration: GunduaTheme.motion(context),
              child: Wrap(
                key: ValueKey(status),
                spacing: GunduaTheme.spaceSm,
                runSpacing: GunduaTheme.spaceXs,
                children: [
                  ..._actionButtons(context, person, store, status),
                  OutlinedButton(
                    onPressed: () => _openProfile(context, person, store),
                    child: const Text('Ver perfil'),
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

List<Widget> _actionButtons(
  BuildContext context,
  DemoPerson person,
  DemoFriendsStore store,
  Friendship status,
) {
  switch (status) {
    case Friendship.friend:
      return [
        TextButton(
          onPressed: () =>
              _change(context, store, person, Friendship.suggestion),
          child: const Text('Remover'),
        ),
      ];
    case Friendship.incoming:
      return [
        FilledButton(
          onPressed: () => _change(context, store, person, Friendship.friend),
          child: const Text('Aceitar'),
        ),
        TextButton(
          onPressed: () =>
              _change(context, store, person, Friendship.dismissed),
          child: const Text('Recusar'),
        ),
      ];
    case Friendship.outgoing:
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: Text(
            'Pedido enviado',
            style: TextStyle(
              color: GunduaTheme.forest,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton(
          onPressed: () =>
              _change(context, store, person, Friendship.suggestion),
          child: const Text('Cancelar'),
        ),
      ];
    case Friendship.suggestion:
      return [
        FilledButton.icon(
          onPressed: () => _change(context, store, person, Friendship.outgoing),
          icon: const Icon(Icons.person_add_alt_1, size: 17),
          label: const Text('Adicionar amigo'),
        ),
      ];
    case Friendship.dismissed:
      return [
        const Text(
          'Pedido recusado',
          style: TextStyle(color: GunduaTheme.muted),
        ),
      ];
  }
}

class _Tags extends StatelessWidget {
  const _Tags(this.tags);
  final List<String> tags;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: GunduaTheme.spaceMd,
    runSpacing: GunduaTheme.spaceXs,
    children: [
      for (final tag in tags)
        Text(
          tag,
          style: const TextStyle(
            color: GunduaTheme.forest,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
    ],
  );
}

class DemoProfilePage extends StatefulWidget {
  const DemoProfilePage({
    super.key,
    required this.person,
    this.store,
    this.embedded = false,
  });
  final DemoPerson person;
  final DemoFriendsStore? store;
  final bool embedded;
  @override
  State<DemoProfilePage> createState() => _DemoProfilePageState();
}

class _DemoProfilePageState extends State<DemoProfilePage> {
  late final DemoFriendsStore _store =
      widget.store ?? DemoFriendsStore.instance;
  @override
  void initState() {
    super.initState();
    unawaited(_store.load());
  }

  @override
  Widget build(BuildContext context) {
    final person = widget.person;
    final own = person.id == DemoNetwork.me.id;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: widget.embedded ? null : 98,
        leading: widget.embedded
            ? null
            : TextButton.icon(
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Voltar'),
              ),
        title: Text(own ? 'O meu perfil' : 'Perfil'),
        actions: [
          if (own)
            IconButton(
              tooltip: 'Definições da conta',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
              ),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          if (!_store.ready) {
            return const Center(child: CircularProgressIndicator());
          }
          final status = _store.status(person.id);
          final label = switch (status) {
            Friendship.friend => 'Amigo',
            Friendship.incoming => 'Pedido recebido',
            Friendship.outgoing => 'Pedido enviado',
            Friendship.suggestion => 'Adicionar',
            Friendship.dismissed => 'Pedido recusado',
          };
          return ListView(
            padding: EdgeInsets.fromLTRB(18, 8, 18, widget.embedded ? 120 : 36),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Card(
                        margin: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                GunduaTheme.spaceLg,
                                GunduaTheme.spaceLg,
                                GunduaTheme.spaceLg,
                                0,
                              ),
                              child: DemoAvatar(person: person, size: 112),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                18,
                                12,
                                18,
                                18,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    person.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '@${person.handle}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.location_on_outlined,
                                        size: 17,
                                        color: GunduaTheme.muted,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(person.city),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Text(person.bio),
                                  const SizedBox(height: 12),
                                  _Tags(person.tags),
                                  const SizedBox(height: 18),
                                  const Divider(height: 1),
                                  const SizedBox(height: 14),
                                  Row(
                                    children: [
                                      _stat(
                                        own
                                            ? _store.count(Friendship.friend)
                                            : person.friends +
                                                  (status == Friendship.friend
                                                      ? 1
                                                      : 0),
                                        'Amigos',
                                      ),
                                      _stat(person.visits, 'Visitas'),
                                      _stat(person.reviews, 'Avaliações'),
                                      _stat(person.posts.length, 'Publicações'),
                                    ],
                                  ),
                                  if (!own) ...[
                                    const SizedBox(height: 16),
                                    if (status != Friendship.suggestion &&
                                        status != Friendship.outgoing)
                                      Text(
                                        label,
                                        style: const TextStyle(
                                          color: GunduaTheme.forest,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    const SizedBox(height: GunduaTheme.spaceSm),
                                    AnimatedSwitcher(
                                      duration: GunduaTheme.motion(context),
                                      child: Wrap(
                                        key: ValueKey(status),
                                        spacing: GunduaTheme.spaceSm,
                                        runSpacing: GunduaTheme.spaceXs,
                                        children: _actionButtons(
                                          context,
                                          person,
                                          _store,
                                          status,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (own) ...[
                                    const SizedBox(height: 12),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: () => Navigator.of(context)
                                              .push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      const ExperiencesScreen(),
                                                ),
                                              ),
                                          icon: const Icon(
                                            Icons.bookmark_outline,
                                            size: 18,
                                          ),
                                          label: const Text(
                                            'As minhas experiências',
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => Navigator.of(context)
                                              .push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      const ProfileScreen(),
                                                ),
                                              ),
                                          child: const Text('Gerir conta'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Atividade recente',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),

                      const SizedBox(height: 12),
                      for (final post in person.posts)
                        _PostCard(person: person, post: post, store: _store),
                      const SizedBox(height: 10),
                      Text(
                        'Perfil e publicações fictícios · demonstração académica',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (own) ...[
                        const SizedBox(height: 16),
                        const AddPlaceAction(),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _stat(int number, String label) => Expanded(
    child: Column(
      children: [
        Text(
          '$number',
          style: GunduaTheme.tabularNumbers.copyWith(
            fontSize: 22,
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
  );
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.person,
    required this.post,
    required this.store,
    this.showAuthor = false,
  });
  final DemoPerson person;
  final DemoPost post;
  final DemoFriendsStore store;
  final bool showAuthor;
  @override
  Widget build(BuildContext context) {
    final liked = store.liked(post.id);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showAuthor) ...[
              InkWell(
                onTap: () => _openProfile(context, person, store),
                child: Row(
                  children: [
                    DemoAvatar(person: person, size: 36),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        person.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Icon(Icons.chevron_right, size: 18),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    post.dateLabel,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (post.rating != null) ...[
                  const Icon(
                    Icons.star_rounded,
                    color: GunduaTheme.accent,
                    size: 18,
                  ),
                  Text(
                    '${post.rating}/5',
                    style: GunduaTheme.tabularNumbers.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(post.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(post.text),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PlaceDetailsScreen(place: post.place),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.place_outlined,
                      color: GunduaTheme.accent,
                      size: 19,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '${post.place['name']}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
            const Divider(height: 12),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => store.toggleLike(post.id),
                  icon: ActionFeedback(active: liked, size: 19),
                  label: Text(
                    '${post.likes + (liked ? 1 : 0)} gostos',
                    style: GunduaTheme.tabularNumbers,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
