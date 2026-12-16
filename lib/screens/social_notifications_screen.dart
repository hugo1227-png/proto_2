import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;

import '../widgets/content_state.dart';
import '../theme/gundua_theme.dart';

import '../services/social_api_service.dart';
import '../services/api_page.dart';
import '../widgets/load_more_button.dart';
import '../widgets/real_social_widgets.dart';
import '../services/notification_navigation.dart';
import 'push_settings_screen.dart';

class SocialNotificationsScreen extends StatefulWidget {
  const SocialNotificationsScreen({super.key});
  @override
  State<SocialNotificationsScreen> createState() =>
      _SocialNotificationsScreenState();
}

class _SocialNotificationsScreenState extends State<SocialNotificationsScreen> {
  final _api = SocialApiService();
  late Future<({ApiPage<SocialNotification> page, int unread})> _inbox = _api
      .notifications();
  bool _busy = false;

  void _reload() => setState(() => _inbox = _api.notifications());

  Future<void> _more(ApiPage<SocialNotification> current) async {
    final previous = _inbox;
    final offset = current.nextOffset;
    if (offset == null) return;
    final next = await _api.notifications(offset: offset);
    if (mounted && identical(previous, _inbox)) {
      setState(
        () => _inbox = SynchronousFuture((
          page: current.append(next.page, (item) => item.id),
          unread: next.unread,
        )),
      );
    }
  }

  Future<void> _readAll() async {
    setState(() => _busy = true);
    try {
      await _api.readAllNotifications();
      if (mounted) _reload();
    } catch (error) {
      if (mounted) socialMessage(context, socialError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(SocialNotification item) async {
    setState(() => _busy = true);
    try {
      final current = await _api.notification(item.id);
      if (!current.read) await _api.readNotification(current.id);
      if (!mounted) return;
      _reload();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => notificationDestination(current),
        ),
      );
      if (mounted) _reload();
    } catch (error) {
      if (mounted) {
        socialMessage(
          context,
          'Esta notificação já não está disponível ou não foi possível abri-la.',
        );
        _reload();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _dismiss(SocialNotification item) async {
    setState(() => _busy = true);
    try {
      await _api.dismissPerson(item.actor.id);
      if (mounted) _reload();
    } catch (e) {
      if (mounted) socialMessage(context, socialError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notificações'),
      actions: [
        IconButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(builder: (_) => const PushSettingsScreen()),
          ),
          icon: const Icon(Icons.settings_outlined),
          tooltip: 'Preferências',
        ),
        IconButton(
          onPressed: _busy ? null : _reload,
          icon: const Icon(Icons.refresh),
          tooltip: 'Atualizar',
        ),
      ],
    ),
    body: FutureBuilder<({ApiPage<SocialNotification> page, int unread})>(
      future: _inbox,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SingleChildScrollView(child: ContentSkeleton());
        }
        if (snapshot.hasError) {
          return Center(
            child: SocialRetry(error: snapshot.error, onRetry: _reload),
          );
        }
        final data = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(minHeight: 3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${data.unread} por ler',
                    style: GunduaTheme.tabularNumbers.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _busy || data.unread == 0 ? null : _readAll,
                  child: const Text('Marcar todas como lidas'),
                ),
              ],
            ),
            if (data.page.items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Ainda não tens notificações.'),
              ),
            for (final item in data.page.items)
              Card(
                child: ListTile(
                  onTap: _busy ? null : () => _open(item),
                  leading: Icon(
                    item.type == 'like'
                        ? Icons.favorite_outline
                        : ['comment', 'reply', 'mention'].contains(item.type)
                        ? Icons.chat_bubble_outline
                        : Icons.person_add_alt_1,
                  ),
                  title: Text(
                    item.message,
                    style: TextStyle(
                      fontWeight: item.read
                          ? FontWeight.normal
                          : FontWeight.bold,
                    ),
                  ),
                  subtitle: item.createdAt == null
                      ? null
                      : Text(
                          MaterialLocalizations.of(context)
                              .formatShortDate(item.createdAt!.toLocal()),
                        ),
                  trailing: item.type == 'match'
                      ? PopupMenuButton<String>(
                          tooltip: 'Opções da sugestão',
                          enabled: !_busy,
                          onSelected: (_) => _dismiss(item),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'dismiss',
                              child: Text('Não tenho interesse'),
                            ),
                          ],
                        )
                      : item.read
                      ? null
                      : const Icon(
                          Icons.circle,
                          size: 10,
                          color: GunduaTheme.accent,
                        ),
                ),
              ),
            if (data.page.nextOffset != null)
              LoadMoreButton(
                key: ValueKey(data.page.nextOffset),
                onLoad: () => _more(data.page),
              ),
          ],
        );
      },
    ),
  );
}
