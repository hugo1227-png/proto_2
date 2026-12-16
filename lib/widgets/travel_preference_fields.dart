import 'package:flutter/material.dart';

import '../services/travel_preferences.dart';
import '../theme/gundua_theme.dart';

/// Shared questions and chips for the standalone onboarding and the profile editor.
class TravelPreferenceFields extends StatelessWidget {
  const TravelPreferenceFields({
    super.key,
    required this.step,
    required this.value,
    required this.onChanged,
    this.busy = false,
  });

  static const keys = ['interests', 'styles', 'categories'];
  static const titles = [
    'O que te move?',
    'Como gostas de viajar?',
    'O que queres descobrir?',
  ];
  static const descriptions = [
    'Seleciona os temas que mais te interessam.',
    'Escolhe os estilos que combinam contigo.',
    'Diz-nos que lugares e experiências queres encontrar.',
  ];

  final int step;
  final TravelPreferences value;
  final VoidCallback onChanged;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final key = keys[step];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titles[step], style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: GunduaTheme.spaceSm),
        Text(
          descriptions[step],
          style: const TextStyle(color: GunduaTheme.muted),
        ),
        const SizedBox(height: GunduaTheme.spaceXl),
        Wrap(
          spacing: GunduaTheme.spaceSm,
          runSpacing: GunduaTheme.spaceSm,
          children: [
            for (final option in travelCatalog[key]!.entries)
              FilterChip(
                label: Text(option.value),
                padding: const EdgeInsets.symmetric(
                  horizontal: GunduaTheme.spaceSm,
                  vertical: GunduaTheme.spaceSm,
                ),
                selected: value.choices[key]!.contains(option.key),
                onSelected: busy
                    ? null
                    : (selected) {
                        if (selected) {
                          value.choices[key]!.add(option.key);
                        } else {
                          value.choices[key]!.remove(option.key);
                        }
                        onChanged();
                      },
              ),
          ],
        ),
        if (step == 2) ...[
          const SizedBox(height: GunduaTheme.spaceLg),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sugestões de pessoas'),
            subtitle: const Text(
              'Descobre pessoas com interesses em comum e permite que também te encontrem.',
            ),
            value: value.matching,
            onChanged: busy
                ? null
                : (enabled) {
                    value.matching = enabled;
                    onChanged();
                  },
          ),
        ],
      ],
    );
  }
}
