import 'package:flutter/material.dart';

import '../theme/gundua_theme.dart';

/// Visual feedback only: the owning screen keeps the real async action/state.
class ActionFeedback extends StatelessWidget {
  const ActionFeedback({
    super.key,
    required this.active,
    this.busy = false,
    this.activeIcon = Icons.favorite_rounded,
    this.inactiveIcon = Icons.favorite_border_rounded,
    this.color = GunduaTheme.accent,
    this.size = 22,
    this.inactiveColor = GunduaTheme.ink,
  });

  final bool active, busy;
  final IconData activeIcon, inactiveIcon;
  final Color color, inactiveColor;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: AnimatedSwitcher(
      duration: GunduaTheme.motion(context),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: .84, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: busy
          ? SizedBox.square(
              key: const ValueKey('pending'),
              dimension: size - 4,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          : Icon(
              active ? activeIcon : inactiveIcon,
              key: ValueKey(active),
              color: active ? color : inactiveColor,
              size: size,
            ),
    ),
  );
}
