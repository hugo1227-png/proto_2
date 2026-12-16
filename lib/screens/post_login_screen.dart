import 'package:flutter/material.dart';

import '../services/travel_preferences.dart';
import 'main_navigation_screen.dart';
import 'travel_onboarding_screen.dart';

/// Authenticated entry point, shared by login, registration and restored sessions.
/// The backend (or local account store) owns the completion flag per user.
class PostLoginScreen extends StatefulWidget {
  const PostLoginScreen({super.key, this.loadPreferences, this.homeBuilder});

  final Future<TravelPreferences> Function()? loadPreferences;
  final WidgetBuilder? homeBuilder;

  @override
  State<PostLoginScreen> createState() => _PostLoginScreenState();
}

class _PostLoginScreenState extends State<PostLoginScreen> {
  TravelPreferences? _preferences;
  bool _failed = false;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final value =
          await (widget.loadPreferences ?? TravelPreferencesService().load)();
      if (!mounted) return;
      setState(() {
        _preferences = value;
        _completed = value.completed;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_completed) {
      return widget.homeBuilder?.call(context) ?? const MainNavigationScreen();
    }
    final preferences = _preferences;
    if (preferences != null) {
      return TravelOnboardingScreen(
        initialPreferences: preferences,
        onCompleted: () => setState(() => _completed = true),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _failed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Não foi possível carregar as tuas preferências.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _load,
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  )
                : const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('A preparar a tua experiência…'),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
