import 'package:flutter/material.dart';

import '../services/social_api_service.dart';
import '../theme/gundua_theme.dart';
import 'real_social_widgets.dart';

/// The relationship is loaded from the server, not inferred from followers.
class FriendshipActions extends StatefulWidget {
  const FriendshipActions({
    super.key,
    required this.personId,
    this.initial,
    this.onChanged,
    this.api,
  });
  final String personId;
  final String? initial;
  final VoidCallback? onChanged;
  final SocialApiService? api;
  @override
  State<FriendshipActions> createState() => _FriendshipActionsState();
}

class _FriendshipActionsState extends State<FriendshipActions> {
  late final _api = widget.api ?? SocialApiService();
  late Future<String> _state = widget.initial == null
      ? _api.friendship(widget.personId)
      : Future.value(widget.initial!);
  bool _busy = false;
  void _reload() => setState(() => _state = _api.friendship(widget.personId));
  Future<void> _act(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final state = await _api.friendAction(widget.personId, action);
      if (!mounted) return;
      setState(() => _state = Future.value(state));
      widget.onChanged?.call();
    } catch (error) {
      if (mounted) {
        socialMessage(context, socialError(error));
        _reload();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _state,
    builder: (context, snap) {
      if (_busy || snap.connectionState == ConnectionState.waiting) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      }
      if (snap.hasError) {
        return SocialRetry(error: snap.error, onRetry: _reload);
      }
      final state = snap.data ?? 'none';
      final Widget content = switch (state) {
        'incoming' => Wrap(
          key: const ValueKey('incoming'),
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton.icon(
              onPressed: () => _act('accept'),
              icon: const Icon(Icons.check),
              label: const Text('Aceitar'),
            ),
            OutlinedButton(
              onPressed: () => _act('decline'),
              child: const Text('Recusar'),
            ),
          ],
        ),
        'outgoing' => Wrap(
          key: const ValueKey('outgoing'),
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            const Text('Pedido enviado'),
            TextButton(
              onPressed: () => _act('cancel'),
              child: const Text('Cancelar pedido'),
            ),
          ],
        ),
        'friends' => Wrap(
          key: const ValueKey('friends'),
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            const Icon(Icons.check_circle_outline, color: GunduaTheme.forest),
            const Text('Amigos'),
            TextButton(
              onPressed: () async {
                final yes = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Remover amizade?'),
                    content: const Text(
                      'A relação de seguidores não será alterada.',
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
                if (yes == true && mounted) await _act('remove');
              },
              child: const Text('Remover amizade'),
            ),
          ],
        ),
        _ => FilledButton.icon(
          key: const ValueKey('none'),
          onPressed: () => _act('request'),
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Adicionar amigo'),
        ),
      };
      return AnimatedSwitcher(
        duration: GunduaTheme.motion(context),
        child: content,
      );
    },
  );
}
