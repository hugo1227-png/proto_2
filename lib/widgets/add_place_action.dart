import 'package:flutter/material.dart';

import '../screens/add_place_screen.dart';

/// The same contribution action on the account and the demo's own profile.
class AddPlaceAction extends StatelessWidget {
  const AddPlaceAction({super.key});

  Future<void> _open(BuildContext context) async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const AddPlaceScreen()),
    );
    if (created == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lugar adicionado. Já aparece na pesquisa.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 54,
    child: FilledButton.icon(
      onPressed: () => _open(context),
      icon: const Icon(Icons.add_location_alt_outlined),
      label: const Text('Adicionar lugar'),
      style: FilledButton.styleFrom(
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
