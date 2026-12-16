import 'package:flutter/material.dart';

import 'services/community_places_store.dart';
import 'services/gundua_api_client.dart';
import 'services/location_service.dart';
import 'services/profile_service.dart';
import 'screens/welcome_get_started_screen.dart';

import 'screens/splash_screen.dart';
import 'theme/gundua_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GunduaApp());
  await CommunityPlacesStore.instance.load();
}

class GunduaApp extends StatefulWidget {
  const GunduaApp({super.key});

  @override
  State<GunduaApp> createState() => _GunduaAppState();
}

class _GunduaAppState extends State<GunduaApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  @override
  void initState() {
    super.initState();
    GunduaApiClient.sessionExpired.addListener(_expired);
  }

  @override
  void dispose() {
    GunduaApiClient.sessionExpired.removeListener(_expired);
    super.dispose();
  }

  void _expired() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await ProfileService().clearCachedServerProfile();
        await LocationPreferenceService().clear();
      } catch (_) {
        /* expired credentials are already invalid */
      }
      if (!mounted) return;
      _navigator.currentState?.pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(
          builder: (_) => const WelcomeGetStartedScreen(),
        ),
        (_) => false,
      );
      _messenger.currentState?.showSnackBar(
        const SnackBar(
          content: Text('A sessão expirou. Inicia sessão novamente.'),
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      title: 'GUNDUA',
      debugShowCheckedModeBanner: false,
      theme: GunduaTheme.light(),
      home: const SplashScreen(),
    );
  }
}
