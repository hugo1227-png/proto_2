import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/content_state.dart';
import '../theme/gundua_theme.dart';
import '../services/user_message.dart';
import '../services/gundua_api_client.dart';
import '../services/profile_service.dart';
import '../services/location_service.dart';
import '../services/place_search_service.dart';
import 'welcome_get_started_screen.dart';

Future<String?> askSecurityText(
  BuildContext context,
  String title,
  String label, {
  bool secret = false,
}) async {
  String value = '';
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        autofocus: true,
        obscureText: secret,
        decoration: InputDecoration(labelText: label),
        onChanged: (v) => value = v,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, value),
          child: const Text('Confirmar'),
        ),
      ],
    ),
  );
}

Future<void> reportContent(
  BuildContext context,
  String kind,
  String target,
) async {
  final reason = await askSecurityText(
    context,
    'Denunciar conteúdo',
    'Motivo (até 500 caracteres)',
  );
  if (reason == null || reason.trim().isEmpty || !context.mounted) return;
  try {
    await GunduaApiClient().post('/security/reports', {
      'kind': kind,
      'targetId': target,
      'reason': reason,
    });
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Denúncia enviada para revisão.')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(UserMessage.error(e))));
    }
  }
}

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});
  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  final api = GunduaApiClient();
  bool busy = false;
  late Future<dynamic> blocks = api.get('/security/blocks');
  late Future<dynamic> matching = api.get('/social/matching/preferences');
  late Future<dynamic> discoverability = api.get('/security/discoverability');
  void msg(Object e) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(UserMessage.error(e))));
    }
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
    } catch (e) {
      msg(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> endSession({bool deleted = false}) async {
    await ProfileService().signOut();
    await LocationPreferenceService().clear();
    final prefs = await SharedPreferences.getInstance();
    // Remove app-owned local data on this device after an explicit deletion.
    if (deleted) {
      for (final key
          in prefs.getKeys().where((k) => k.startsWith('gundua_')).toList()) {
        await prefs.remove(key);
      }
    }
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WelcomeGetStartedScreen()),
        (_) => false,
      );
    }
  }

  Future<void> change() async {
    final current = await askSecurityText(
      context,
      'Alterar palavra-passe',
      'Palavra-passe atual',
      secret: true,
    );
    if (current == null || !mounted) return;
    final next = await askSecurityText(
      context,
      'Nova palavra-passe',
      'Pelo menos 8 caracteres',
      secret: true,
    );
    if (next == null || !mounted) return;
    await run(() async {
      await api.post('/security/password', {
        'currentPassword': current,
        'password': next,
      });
      await endSession();
    });
  }

  Future<void> remove() async {
    final confirmation = await askSecurityText(
      context,
      'Eliminar conta definitivamente',
      'Escreve ELIMINAR',
    );
    if (confirmation != 'ELIMINAR' || !mounted) return;
    final pass = await askSecurityText(
      context,
      'Confirmar eliminação',
      'Palavra-passe',
      secret: true,
    );
    if (pass == null || !mounted) return;
    await run(() async {
      await api.post('/security/delete-account', {
        'confirmation': confirmation,
        'password': pass,
      });
      await endSession(deleted: true);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacidade e segurança')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (busy) const LinearProgressIndicator(minHeight: 3),
        if (!GunduaApiClient.isConfigured)
          const Text('Inicia sessão para gerir as definições da tua conta.')
        else ...[
          const Text(
            'A sessão mantém-se durante até 24 horas. Podes terminá-la a qualquer momento.',
          ),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Alterar palavra-passe'),
            onTap: busy ? null : change,
          ),
          FutureBuilder<dynamic>(
            future: matching,
            builder: (context, s) {
              if (s.hasError) {
                return ContentRetry(
                  message: 'Não foi possível carregar as sugestões de pessoas.',
                  onRetry: () => setState(
                    () => matching = api.get('/social/matching/preferences'),
                  ),
                );
              }
              if (!s.hasData) return const LinearProgressIndicator();
              return SwitchListTile(
                title: const Text('Sugestões de pessoas'),
                subtitle: const Text(
                  'Recebe e permite sugestões de pessoas com interesses em comum.',
                ),
                value: (s.data as Map)['enabled'] == true,
                onChanged: busy
                    ? null
                    : (v) => run(() async {
                        await api.put('/social/matching/preferences', {
                          'enabled': v,
                        });
                        if (mounted) {
                          setState(
                            () => matching = api.get(
                              '/social/matching/preferences',
                            ),
                          );
                        }
                      }),
              );
            },
          ),
          FutureBuilder<dynamic>(
            future: discoverability,
            builder: (context, s) {
              if (s.hasError) {
                return ListTile(
                  title: const Text('Não foi possível carregar a visibilidade'),
                  trailing: IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: () => setState(
                      () => discoverability = api.get(
                        '/security/discoverability',
                      ),
                    ),
                  ),
                );
              }
              if (!s.hasData) return const LinearProgressIndicator();
              return SwitchListTile(
                title: const Text('Aparecer na pesquisa'),
                subtitle: const Text(
                  'Permite que outras pessoas te encontrem pelo nome ou recebam sugestões do teu perfil. Não torna o perfil privado.',
                ),
                value: (s.data as Map)['searchable'] == true,
                onChanged: busy
                    ? null
                    : (v) => run(() async {
                        await api.put('/security/discoverability', {
                          'searchable': v,
                        });
                        if (mounted) {
                          setState(
                            () => discoverability = api.get(
                              '/security/discoverability',
                            ),
                          );
                        }
                      }),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Limpar categorias de pesquisa'),
            subtitle: const Text(
              'Remove os sinais de pesquisa da personalização.',
            ),
            onTap: busy
                ? null
                : () => run(() async {
                    await SearchHistoryService().clear();
                    msg('Histórico de categorias eliminado.');
                  }),
          ),
          ListTile(
            leading: const Icon(Icons.location_off_outlined),
            title: const Text('Limpar localização guardada'),
            onTap: busy
                ? null
                : () => run(() async {
                    await api.delete('/me/location');
                    await LocationPreferenceService().clear();
                    msg('Localização guardada eliminada.');
                  }),
          ),
          const Divider(),
          const Text(
            'Utilizadores bloqueados',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          FutureBuilder<dynamic>(
            future: blocks,
            builder: (context, s) {
              if (s.hasError) {
                return ContentRetry(
                  message:
                      'Não foi possível carregar os utilizadores bloqueados.',
                  onRetry: () =>
                      setState(() => blocks = api.get('/security/blocks')),
                );
              }
              if (!s.hasData) return const LinearProgressIndicator();
              final items = (s.data as Map)['items'] as List;
              return Column(
                children: [
                  if (items.isEmpty)
                    const ListTile(title: Text('Nenhum utilizador bloqueado.')),
                  for (final u in items)
                    ListTile(
                      title: Text('${u['name']}'),
                      trailing: TextButton(
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                await api.delete(
                                  '/security/blocks/${Uri.encodeComponent(u['id'] as String)}',
                                );
                                if (mounted) {
                                  setState(
                                    () => blocks = api.get('/security/blocks'),
                                  );
                                }
                              }),
                        child: const Text('Desbloquear'),
                      ),
                    ),
                ],
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(
              Icons.delete_forever_outlined,
              color: GunduaTheme.danger,
            ),
            title: const Text(
              'Eliminar conta',
              style: TextStyle(color: GunduaTheme.danger),
            ),
            subtitle: const Text(
              'Operação irreversível. Remove os dados associados à conta.',
            ),
            onTap: busy ? null : remove,
          ),
        ],
      ],
    ),
  );
}
