import 'package:flutter/material.dart';

import '../services/travel_preferences.dart';
import '../theme/gundua_theme.dart';
import '../widgets/travel_preference_fields.dart';

/// Standalone onboarding, also reused as the preference editor from the profile.
class TravelOnboardingScreen extends StatefulWidget {
  const TravelOnboardingScreen({
    super.key,
    this.initialPreferences,
    this.onCompleted,
  });

  final TravelPreferences? initialPreferences;
  final VoidCallback? onCompleted;

  @override
  State<TravelOnboardingScreen> createState() => _TravelOnboardingScreenState();
}

class _TravelOnboardingScreenState extends State<TravelOnboardingScreen> {
  final _service = TravelPreferencesService();
  TravelPreferences? _preferences;
  int _step = 0;
  bool _busy = false;
  String? _error;
  bool get _onboarding => widget.onCompleted != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPreferences;
    if (initial != null) {
      _preferences = TravelPreferences(initial.toJson());
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await _service.load();
      if (mounted) setState(() => _preferences = data);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Não foi possível carregar as preferências.');
      }
    }
  }

  Future<void> _finish({bool skip = false}) async {
    if (_busy || _preferences == null) return;
    setState(() => _busy = true);
    try {
      // Do not mutate the loaded draft or erase previous choices on a failed save.
      final value = skip
          ? TravelPreferences()
          : TravelPreferences(_preferences!.toJson());
      await _service.save(value);
      if (!mounted) return;
      final completed = widget.onCompleted;
      if (completed != null) {
        completed();
      } else {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível guardar. Tenta novamente.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = _preferences;
    final key = TravelPreferenceFields.keys[_step];
    return PopScope(
      canPop: !_onboarding && !_busy,
      child: Scaffold(
        backgroundColor: GunduaTheme.canvas,
        appBar: AppBar(
          automaticallyImplyLeading: !_onboarding,
          leading: _onboarding && _step > 0
              ? IconButton(
                  tooltip: 'Voltar',
                  onPressed: _busy ? null : () => setState(() => _step--),
                  icon: const Icon(Icons.arrow_back),
                )
              : null,
          title: Text(
            _onboarding ? 'Personaliza a tua viagem' : 'Preferências de viagem',
            maxLines: 2,
          ),
          actions: [
            if (_onboarding)
              TextButton(
                onPressed: _busy || value == null
                    ? null
                    : () => _finish(skip: true),
                child: const Text('Saltar'),
              ),
          ],
        ),
        body: SafeArea(
          child: value == null
              ? Center(
                  child: _error == null
                      ? const CircularProgressIndicator()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!),
                            TextButton(
                              onPressed: _load,
                              child: const Text('Tentar novamente'),
                            ),
                          ],
                        ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: GunduaTheme.contentMaxWidth,
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            GunduaTheme.spaceXl,
                            GunduaTheme.spaceMd,
                            GunduaTheme.spaceXl,
                            0,
                          ),
                          child: Row(
                            children: [
                              for (
                                var i = 0;
                                i < TravelPreferenceFields.keys.length;
                                i++
                              )
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    child: LinearProgressIndicator(
                                      value: i <= _step ? 1 : 0,
                                      minHeight: 5,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView(
                            key: ValueKey(_step),
                            padding: const EdgeInsets.all(GunduaTheme.spaceXl),
                            children: [
                              Text(
                                'Passo ${_step + 1} de 3',
                                style: GunduaTheme.tabularNumbers.copyWith(
                                  color: GunduaTheme.muted,
                                ),
                              ),
                              const SizedBox(height: GunduaTheme.spaceLg),
                              TravelPreferenceFields(
                                step: _step,
                                value: value,
                                busy: _busy,
                                onChanged: () => setState(() {}),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${value.choices[key]!.length} selecionados',
                                style: GunduaTheme.tabularNumbers,
                              ),
                              const SizedBox(height: 10),
                              FilledButton(
                                onPressed: _busy
                                    ? null
                                    : () {
                                        if (_step < 2) {
                                          setState(() => _step++);
                                        } else {
                                          _finish();
                                        }
                                      },
                                child: _busy
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        _step < 2
                                            ? 'Continuar'
                                            : 'Guardar preferências',
                                      ),
                              ),
                              if (_step > 0)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => setState(() => _step--),
                                  child: const Text('Voltar'),
                                ),
                            ],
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
}
