import 'package:flutter/material.dart';

import '../services/profile_service.dart';
import '../theme/gundua_theme.dart';
import 'post_login_screen.dart';
import 'welcome_get_started_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
    _scale = Tween<double>(
      begin: .86,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
    _controller.forward();
    _navigate();
  }

  bool _failed = false;

  Future<void> _navigate() async {
    if (mounted) setState(() => _failed = false);
    try {

      final results = await Future.wait<dynamic>([
        Future<void>.delayed(const Duration(seconds: 2)),
        ProfileService().isLoggedIn(),
      ]);
      if (!mounted) return;
      final signedIn = results[1] as bool;
      await Navigator.of(context).pushReplacement<void, void>(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 450),
          pageBuilder: (_, animation, _) => signedIn
              ? const PostLoginScreen()
              : const WelcomeGetStartedScreen(),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GunduaTheme.canvas,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: FadeTransition(
              opacity: _fade,
              child: ScaleTransition(
                scale: _scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 90,
                      height: 90,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: GunduaTheme.accent,
                        borderRadius: BorderRadius.circular(29),
                      ),
                      child: const Text(
                        'G',
                        style: TextStyle(
                          fontSize: 52,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -3,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'gundua',
                      style: TextStyle(
                        color: GunduaTheme.ink,
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.8,
                      ),
                    ),
                    const SizedBox(height: 7),
                  ],
                ),
              ),
            ),
          ),
          if (_failed)
            Positioned(
              bottom: 40,
              left: 16,
              right: 16,
              child: Column(
                children: [
                  const Text(
                    'Não foi possível verificar a sessão.',
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: _navigate,
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            )
          else
            const Positioned(
              bottom: 56,
              left: 0,
              right: 0,
              child: Center(
                child: SizedBox(
                  width: 21,
                  height: 21,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: GunduaTheme.accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
