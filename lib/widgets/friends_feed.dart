import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;

import 'content_state.dart';
import '../services/travel_preferences.dart';
import '../screens/travel_onboarding_screen.dart';

import '../screens/real_user_profile_screen.dart';
import '../screens/friendships_screen.dart';
import '../screens/social_notifications_screen.dart';
import '../services/gundua_api_client.dart';
import '../services/social_api_service.dart';
import 'real_social_widgets.dart';
import '../services/api_page.dart';
import 'load_more_button.dart';
import '../theme/gundua_theme.dart';

/// Real social feed. No demonstration accounts or interactions are substituted.
class FriendsFeed extends StatefulWidget {
  const FriendsFeed({super.key});
  @override
  State<FriendsFeed> createState() => _FriendsFeedState();
}

class _FriendsFeedState extends State<FriendsFeed> {
  final _api = SocialApiService();
  final _search = TextEditingController();
  late Future<ApiPage<SocialPerson>> _people;
  late Future<ApiPage<SocialActivity>> _feed;
  bool _showAll = false, _friendsOnly = true;
  final Set<String> _dismissing = {};
  String _query = '';
  bool? _matching;
  bool _changingMatching = false, _polling = false;
  Object? _matchingError;
  final Set<String> _followingPending = {};
  int? _unread;
  Timer? _timer;

  int _matchingRequest = 0;

  Future<void> _loadMatching() async {
    final request = ++_matchingRequest;
    try {
      final enabled = await _api.matchingEnabled();
      if (!mounted || request != _matchingRequest) return;
      setState(() {
        _matching = enabled;
        _matchingError = null;
      });
    } catch (error) {
      if (mounted && request == _matchingRequest) {
        setState(() => _matchingError = error);
      }
    }
  }

  Future<void> _toggleMatching(bool enabled) async {
    ++_matchingRequest;
    setState(() => _changingMatching = true);
    try {
      final current = await _api.setMatching(enabled);
      if (!mounted) return;
      setState(() {
        _matching = current;
        _matchingError = null;
      });
      TravelPreferencesService.changed.value++;
    } catch (error) {
      if (mounted) socialMessage(context, socialError(error));
    } finally {
      if (mounted) setState(() => _changingMatching = false);
    }
  }

  Future<void> _loadUnread() async {
    if (_polling) return;
    _polling = true;
    try {
      final unread = await _api.unreadNotifications();
      if (mounted) setState(() => _unread = unread);
    } catch (_) {
      if (mounted) setState(() => _unread = null);
    } finally {
      _polling = false;
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SocialNotificationsScreen(),
      ),
    );
    if (mounted) unawaited(_loadUnread());
  }

  @override
  void initState() {
    super.initState();
    TravelPreferencesService.changed.addListener(_refresh);
    if (GunduaApiClient.isConfigured) {
      _people = _api.recommendationsPage();
      _feed = _api.feedPage(friendsOnly: _friendsOnly);
      unawaited(_loadMatching());
      unawaited(_loadUnread());
      _timer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => unawaited(_loadUnread()),
      );
    }
  }

  @override
  void dispose() {
    TravelPreferencesService.changed.removeListener(_refresh);
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _find() => setState(() {
    _query = _search.text.trim();
    _showAll = _query.isNotEmpty;
    _people = _query.isEmpty
        ? _api.recommendationsPage()
        : _api.searchPage(_query);
  });
  void _refresh() {
    if (!mounted || !GunduaApiClient.isConfigured) return;
    setState(() {
      _people = _query.isEmpty
          ? _api.recommendationsPage()
          : _api.searchPage(_query);
      _feed = _api.feedPage(friendsOnly: _friendsOnly);
    });
    if (!_changingMatching) unawaited(_loadMatching());
    unawaited(_loadUnread());
  }

  Future<void> _morePeople(ApiPage<SocialPerson> current) async {
    final previous = _people;
    final offset = current.nextOffset;
    if (offset == null) return;
    final next = _query.isEmpty
        ? await _api.recommendationsPage(offset: offset)
        : await _api.searchPage(_query, offset: offset);
    if (mounted && identical(previous, _people)) {
      setState(
        () => _people = SynchronousFuture(
          current.append(next, (item) => item.id),
        ),
      );
    }
  }

  Future<void> _moreFeed(ApiPage<SocialActivity> current) async {
    final previous = _feed;
    final offset = current.nextOffset;
    if (offset == null) return;
    final next = await _api.feedPage(friendsOnly: _friendsOnly, offset: offset);
    if (mounted && identical(previous, _feed)) {
      setState(
        () =>
            _feed = SynchronousFuture(current.append(next, (item) => item.id)),
      );
    }
  }

  Future<void> _follow(SocialPerson person) async {
    if (_followingPending.contains(person.id) || person.isFollowing) return;
    setState(() => _followingPending.add(person.id));
    try {
      await _api.setFollowing(person);
      if (!mounted) return;
      socialMessage(context, 'Agora segues ${person.name}.');
      _refresh();
    } catch (error) {
      if (mounted) socialMessage(context, socialError(error));
    } finally {
      if (mounted) setState(() => _followingPending.remove(person.id));
    }
  }

  Future<void> _dismiss(SocialPerson person) async {
    if (_dismissing.contains(person.id)) return;
    setState(() => _dismissing.add(person.id));
    try {
      await _api.dismissPerson(person.id);
      if (mounted) {
        socialMessage(context, 'Sugestão ocultada.');
        _refresh();
      }
    } catch (error) {
      if (mounted) socialMessage(context, socialError(error));
    } finally {
      if (mounted) setState(() => _dismissing.remove(person.id));
    }
  }

  Future<void> _open(String? id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RealUserProfileScreen(userId: id),
      ),
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (!GunduaApiClient.isConfigured) {
      return const Padding(
        padding: EdgeInsets.all(22),
        child: Text(
          'Inicia sessão para descobrir pessoas e acompanhar as partilhas dos teus amigos.',
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Amigos e descobertas',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: _openNotifications,
                tooltip: 'Notificações',
                icon: Badge(
                  label: Text(
                    '${_unread ?? 0}',
                    style: GunduaTheme.tabularNumbers,
                  ),
                  isLabelVisible: (_unread ?? 0) > 0,
                  child: const Icon(Icons.notifications_outlined),
                ),
              ),
              IconButton(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                tooltip: 'Atualizar',
              ),
            ],
          ),
          FilledButton.icon(
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const FriendshipsScreen(),
                ),
              );
              if (mounted) _refresh();
            },
            icon: const Icon(Icons.group_outlined),
            label: const Text('As tuas conexões'),
          ),
          TextButton.icon(
            onPressed: () => _open(null),
            icon: const Icon(Icons.people_outline),
            label: const Text('A minha rede'),
          ),
          
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _find(),
            decoration: InputDecoration(
              hintText: 'Pesquisar pessoas',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                onPressed: _find,
                icon: const Icon(Icons.arrow_forward),
                tooltip: 'Pesquisar',
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _query.isEmpty ? 'Quem seguir' : 'Resultados da pesquisa',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          if (_query.isEmpty)
            Text(
              'Pessoas com interesses em comum.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 10),
          FutureBuilder<ApiPage<SocialPerson>>(
            future: _people,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const ContentSkeleton(rows: 2);
              }
              if (snapshot.hasError) {
                return SocialRetry(error: snapshot.error, onRetry: _find);
              }
              final people = _query.isEmpty
                  ? snapshot.data!.items
                        .where((person) => !person.isFollowing)
                        .toList()
                  : snapshot.data!.items;
              if (people.isEmpty) {
                return Text(
                  _query.isNotEmpty
                      ? 'Não encontrámos ninguém com esse nome.'
                      : _matching == false
                      ? 'Ativa as sugestões abaixo para descobrires novas pessoas.'
                      : 'Ainda não temos sugestões para ti. Volta mais tarde ou atualiza as tuas preferências.',
                );
              }
              final visible = _showAll ? people : people.take(4);
              return Column(
                children: [
                  for (final person in visible)
                    Row(
                      children: [
                        Expanded(
                          child: SocialPersonTile(
                            key: ValueKey(person.id),
                            person: person,
                            onTap: () => _open(person.id),
                            onFollow: person.isFollowing
                                ? null
                                : () => _follow(person),
                            followBusy: _followingPending.contains(person.id),
                          ),
                        ),
                        if (_query.isEmpty)
                          PopupMenuButton<String>(
                            tooltip: 'Opções da sugestão',
                            enabled: !_dismissing.contains(person.id),
                            onSelected: (_) => _dismiss(person),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'dismiss',
                                child: Text('Não tenho interesse'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  if (people.length > 4 && _query.isEmpty)
                    TextButton(
                      onPressed: () => setState(() => _showAll = !_showAll),
                      child: Text(
                        _showAll ? 'Ver menos' : 'Ver mais sugestões',
                      ),
                    ),
                  if (_showAll && snapshot.data!.nextOffset != null)
                    LoadMoreButton(
                      key: ValueKey('people-${snapshot.data!.nextOffset}'),
                      onLoad: () => _morePeople(snapshot.data!),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: () async {
              await Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) => const TravelOnboardingScreen(),
                ),
              );
              if (mounted) _refresh();
            },
            icon: const Icon(Icons.tune),
            label: const Text('Editar preferências de viagem'),
          ),
          if (_matchingError != null)
            SocialRetry(
              error: _matchingError,
              onRetry: () => unawaited(_loadMatching()),
            )
          else if (_matching == null)
            const LinearProgressIndicator()
          else
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sugestões de pessoas'),
              subtitle: const Text(
                'Recebe e permite sugestões de pessoas com interesses em comum.',
              ),
              value: _matching!,
              onChanged: _changingMatching ? null : _toggleMatching,
            ),
          const SizedBox(height: 24),
          const Text(
            'Atividade recente',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Amigos'),
                selected: _friendsOnly,
                onSelected: (_) {
                  setState(() {
                    _friendsOnly = true;
                    _feed = _api.feedPage(friendsOnly: true);
                  });
                },
              ),
              ChoiceChip(
                label: const Text('Amigos e a seguir'),
                selected: !_friendsOnly,
                onSelected: (_) {
                  setState(() {
                    _friendsOnly = false;
                    _feed = _api.feedPage();
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          FutureBuilder<ApiPage<SocialActivity>>(
            future: _feed,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const ContentSkeleton(rows: 2);
              }
              if (snapshot.hasError) {
                return SocialRetry(error: snapshot.error, onRetry: _refresh);
              }
              final feed = snapshot.data!.items;
              if (feed.isEmpty) {
                return Text(
                  _friendsOnly
                      ? 'Por aqui ainda não há novidades dos teus amigos.'
                      : 'Adiciona amigos ou segue outros exploradores para veres as suas experiências e avaliações.',
                );
              }
              return Column(
                children: [
                  for (final item in feed)
                    RealActivityCard(
                      key: ValueKey(item.id),
                      activity: item,
                      onOpenProfile: () => _open(item.author.id),
                      onPostClosed: _refresh,
                    ),
                  if (snapshot.data!.nextOffset != null)
                    LoadMoreButton(
                      key: ValueKey('feed-${snapshot.data!.nextOffset}'),
                      onLoad: () => _moreFeed(snapshot.data!),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
