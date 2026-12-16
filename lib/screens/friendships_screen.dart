import 'package:flutter/material.dart';

import '../widgets/content_state.dart';
import '../services/social_api_service.dart';
import '../theme/gundua_theme.dart';
import '../widgets/friendship_actions.dart';
import '../widgets/real_social_widgets.dart';
import 'real_user_profile_screen.dart';

class FriendshipsScreen extends StatefulWidget {
  const FriendshipsScreen({super.key});
  @override
  State<FriendshipsScreen> createState() => _FriendshipsScreenState();
}

class _FriendshipsScreenState extends State<FriendshipsScreen> {
  final _api = SocialApiService();
  late Future<List<FriendshipEntry>> _entries = _api.friendships();
  void _reload() => setState(() => _entries = _api.friendships());
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Amizades'),
      actions: [
        IconButton(
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
          tooltip: 'Atualizar',
        ),
      ],
    ),
    body: FutureBuilder<List<FriendshipEntry>>(
      future: _entries,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const SingleChildScrollView(child: ContentSkeleton());
        }
        if (snap.hasError) {
          return Center(
            child: SocialRetry(error: snap.error, onRetry: _reload),
          );
        }
        final entries = snap.data ?? [];
        return RefreshIndicator(
          onRefresh: () async {
            _reload();
            try {
              await _entries;
            } catch (_) {}
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              for (final section in [
                ('incoming', 'Pedidos recebidos'),
                ('outgoing', 'Pedidos enviados'),
                ('friends', 'Os meus amigos'),
              ]) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    '${section.$2} (${entries.where((e) => e.state == section.$1).length})',
                    style: GunduaTheme.tabularNumbers.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (!entries.any((e) => e.state == section.$1))
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('Ainda não há nada por aqui.'),
                  ),
                for (final entry in entries.where((e) => e.state == section.$1))
                  Card(
                    key: ValueKey('${entry.person.id}:${entry.state}'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: SocialAvatar(person: entry.person),
                            title: Text(entry.person.name),
                            subtitle: entry.person.username.isEmpty
                                ? null
                                : Text('@${entry.person.username}'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => RealUserProfileScreen(
                                    userId: entry.person.id,
                                  ),
                                ),
                              );
                              if (mounted) _reload();
                            },
                          ),
                          FriendshipActions(
                            personId: entry.person.id,
                            initial: entry.state,
                            onChanged: _reload,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Encontra os teus amigos pelo nome na área Friends e adiciona-os através do perfil.',
              ),
            ],
          ),
        );
      },
    ),
  );
}
