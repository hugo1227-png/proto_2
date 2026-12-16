import 'package:flutter/material.dart';

import '../widgets/content_state.dart';
import '../services/gundua_api_client.dart';
import '../services/push_service.dart';

class PushSettingsScreen extends StatefulWidget {
  const PushSettingsScreen({super.key});
  @override
  State<PushSettingsScreen> createState() => _PushSettingsScreenState();
}

class _PushSettingsScreenState extends State<PushSettingsScreen> {
  final _api = GunduaApiClient();
  Map<String, bool>? _settings;
  bool _busy = false;
  String? _error;
  static const labels = {
    'enabled': 'Notificações no dispositivo',
    'friends': 'Pedidos e aceitação de amizades',
    'likes': 'Gostos',
    'comments': 'Comentários e respostas',
    'mentions': 'Identificações',
    'matches': 'Sugestões de pessoas a seguir',
    'follows': 'Novos seguidores',
  };
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await _api.get('/me/push/settings') as Map;
      if (mounted) {
        setState(
          () => _settings = {
            for (final key in labels.keys) key: data[key] == true,
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Não foi possível carregar as definições.');
      }
    }
  }

  Future<void> _save(String key, bool v) async {
    if (_busy) return;
    setState(() => _busy = true);
    final next = {..._settings!, key: v};
    try {
      await _api.put('/me/push/settings', next);
      if (mounted) setState(() => _settings = next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível guardar as definições. Tenta novamente.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enable() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ok = await PushService.instance.sync(requestPermission: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok ? 'Notificações ativadas neste dispositivo.' : 'Não foi possível ativar as notificações. Verifica as permissões nas definições do dispositivo.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível ativar as notificações. Tenta novamente.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notificações')),
    body: _settings == null
        ? Center(
            child: _error == null
                ? const CircularProgressIndicator(
                    semanticsLabel: 'A carregar definições',
                  )
                : ContentRetry(message: _error!, onRetry: _load),
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Personaliza as tuas notificações. Podes sempre consultar todas as novidades na app.',
              ),
              const SizedBox(height: 16),
              if (PushService.supported)
                FilledButton.icon(
                  onPressed: _busy ? null : _enable,
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('Autorizar neste dispositivo'),
                )
              else
                const Text(
                  '',
                ),
              if (_busy)
                const LinearProgressIndicator(
                  semanticsLabel: 'A guardar definições',
                ),
              for (final item in labels.entries)
                SwitchListTile.adaptive(
                  title: Text(item.value),
                  value: _settings![item.key]!,
                  onChanged: _busy ? null : (v) => _save(item.key, v),
                ),
            ],
          ),
  );
}
