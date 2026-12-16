import 'package:flutter/material.dart';

import '../services/social_demo_data.dart';
import '../services/social_store.dart';
import '../theme/gundua_theme.dart';
import '../widgets/social_activity_card.dart';

/// Perfil público apresentado pela área Amigos.
/// Os perfis disponíveis nesta alfa são exemplos locais, não contas reais.
class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key, required this.explorer});

  final DemoExplorer explorer;

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  bool _busy = false;

  Future<void> _toggleFollow() async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await SocialStore.instance.toggleFollow(widget.explorer.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível atualizar.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final explorer = widget.explorer;
    final activities = SocialDemoData.activityFor(explorer.id);

    return Scaffold(
      backgroundColor: GunduaTheme.canvas,
      appBar: AppBar(
        title: const Text(
          'Perfil',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      body: AnimatedBuilder(
        animation: SocialStore.instance,
        builder: (context, _) {
          final isFollowing = SocialStore.instance.isFollowing(explorer.id);
          return ListView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 48),
            children: [
              Center(child: ExplorerAvatar(explorer: explorer, radius: 51)),
              const SizedBox(height: 18),
              Text(
                explorer.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                softWrap: true,
                style: const TextStyle(
                  fontSize: 29,
                  height: 1.18,
                  letterSpacing: -.65,
                  fontWeight: FontWeight.w800,
                  color: GunduaTheme.ink,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                explorer.city,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: GunduaTheme.muted),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  _ProfileStat(
                    value: explorer.followers + (isFollowing ? 1 : 0),
                    label: 'Seguidores',
                  ),
                  _ProfileStat(value: explorer.following, label: 'A seguir'),
                  _ProfileStat(value: explorer.reviews, label: 'Avaliações'),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: _busy ? null : _toggleFollow,
                  style: FilledButton.styleFrom(
                    backgroundColor: isFollowing
                        ? GunduaTheme.sage
                        : GunduaTheme.accent,
                    foregroundColor: isFollowing
                        ? GunduaTheme.forest
                        : Colors.white,
                  ),
                  child: AnimatedSwitcher(
                    duration: GunduaTheme.motion(context),
                    child: _busy
                        ? const SizedBox(
                            key: ValueKey('loading'),
                            width: 21,
                            height: 21,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: GunduaTheme.forest,
                            ),
                          )
                        : Text(
                            isFollowing ? 'Seguindo' : 'Seguir',
                            key: ValueKey(isFollowing),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 11),
              const Text(
                'Perfil de demonstração · Seguimentos guardados neste dispositivo',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: GunduaTheme.muted),
              ),
              const SizedBox(height: 32),
              Text(
                'Atividade de ${explorer.name}',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: GunduaTheme.ink,
                ),
              ),
              const SizedBox(height: 14),
              if (activities.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'Ainda não há atividade para mostrar.',
                    style: TextStyle(color: GunduaTheme.muted),
                  ),
                ),
              for (final activity in activities)
                SocialActivityCard(
                  key: ValueKey(activity.id),
                  activity: activity,
                  showAuthor: false,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          '$value',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: GunduaTheme.ink,
            fontSize: 23,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: GunduaTheme.muted, fontSize: 12),
        ),
      ],
    ),
  );
}
