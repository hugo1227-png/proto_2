import 'package:flutter/material.dart';

import '../theme/gundua_theme.dart';
import 'real_social_widgets.dart';

/// The existing list stays visible while a subsequent page loads or fails.
class LoadMoreButton extends StatefulWidget {
  const LoadMoreButton({super.key, required this.onLoad});
  final Future<void> Function() onLoad;
  @override
  State<LoadMoreButton> createState() => _LoadMoreButtonState();
}

class _LoadMoreButtonState extends State<LoadMoreButton> {
  bool _loading = false;
  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await widget.onLoad();
    } catch (error) {
      if (mounted) socialMessage(context, socialError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      onPressed: _loading ? null : _load,
      child: AnimatedSwitcher(
        duration: GunduaTheme.motion(context),
        child: _loading
            ? const Row(
                key: ValueKey('loading'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: GunduaTheme.spaceSm),
                  Text('A carregar…'),
                ],
              )
            : const Text('Carregar mais', key: ValueKey('ready')),
      ),
    ),
  );
}
