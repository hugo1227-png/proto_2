import 'dart:async';

import '../services/push_service.dart';

import 'dart:ui';

import 'package:flutter/material.dart';

import 'explore_screen.dart';
import '../theme/gundua_theme.dart';
import 'favorites_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import '../services/demo_friends_store.dart';
import '../widgets/demo_friends.dart';

/// Floating, glass-like navigation inspired by iOS 26.
/// Flutter approximation; not Apple's native UIKit Liquid Glass material.
class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(PushService.instance.start(context));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && PushService.supported) {
      unawaited(_syncPush());
    }
  }

  Future<void> _syncPush() async {
    try {
      await PushService.instance.sync();
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(PushService.instance.stop());
    super.dispose();
  }

  int _selectedIndex = 0;
  int _homeRefreshToken = 0;
  int _favoritesRefreshToken = 0;
  int _exploreRefreshToken = 0;
  String? _homeSearchQuery;
  int _searchRequestToken = 0;

  void _select(int index) {
    if (index == _selectedIndex) return;
    setState(() {
      _selectedIndex = index;
      if (index == 0) _homeRefreshToken++;
      if (index == 2) _favoritesRefreshToken++;
      if (index == 1) _exploreRefreshToken++;
    });
  }

  void _search(String query) {
    setState(() {
      _homeSearchQuery = query;
      _searchRequestToken++;
      _selectedIndex = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        refreshToken: _homeRefreshToken,
        onGoExplore: () => _select(1),
        onSearch: _search,
      ),
      ExploreScreen(
        initialQuery: _homeSearchQuery,
        initialQueryToken: _searchRequestToken,
        refreshToken: _exploreRefreshToken,
      ),
      FavoritesScreen(refreshToken: _favoritesRefreshToken),
      const DemoAccess(
        demo: DemoProfilePage(person: DemoNetwork.me, embedded: true),
        regular: ProfileScreen(),
      ),
    ];
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return Scaffold(
      extendBody: true,
      backgroundColor: GunduaTheme.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child: IndexedStack(index: _selectedIndex, children: pages),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: bottom + 12,
            child: _GlassNavigationBar(
              currentIndex: _selectedIndex,
              onSelected: _select,
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassNavigationBar extends StatelessWidget {
  const _GlassNavigationBar({
    required this.currentIndex,
    required this.onSelected,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;

  static const _icons = [
    Icons.home_outlined,
    Icons.explore_outlined,
    Icons.favorite_border,
    Icons.person_outline_rounded,
  ];
  static const _activeIcons = [
    Icons.home_rounded,
    Icons.explore_rounded,
    Icons.favorite_rounded,
    Icons.person_rounded,
  ];
  static const _labels = ['Início', 'Explorar', 'Favoritos', 'Perfil'];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? Colors.black : Colors.white;
    final reduceTransparency = MediaQuery.disableAnimationsOf(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(34),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: reduceTransparency ? 0 : 23,
          sigmaY: reduceTransparency ? 0 : 23,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            color: surface.withValues(alpha: dark ? .82 : .88),
            border: Border.all(
              color: Colors.white.withValues(alpha: dark ? .27 : .78),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: List.generate(_labels.length, (index) {
                final selected = index == currentIndex;
                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: selected,
                    label: _labels[index],
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelected(index),
                      child: AnimatedContainer(
                        duration: GunduaTheme.motion(context),
                        curve: Curves.easeOutCubic,
                        height: MediaQuery.textScalerOf(context).scale(11) > 16
                            ? 72
                            : 57,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            GunduaTheme.nestedRadius(34, 8),
                          ),
                          color: selected
                              ? dark
                                    ? GunduaTheme.accent.withValues(alpha: .35)
                                    : GunduaTheme.coralSoft
                              : Colors.transparent,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              selected ? _activeIcons[index] : _icons[index],
                              color: selected
                                  ? (dark ? Colors.white : GunduaTheme.accent)
                                  : (dark ? Colors.white70 : GunduaTheme.muted),
                              size: 23,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _labels[index],
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? (dark ? Colors.white : GunduaTheme.accent)
                                    : (dark
                                          ? Colors.white70
                                          : GunduaTheme.muted),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
