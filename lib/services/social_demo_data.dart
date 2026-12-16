import 'curated_places_service.dart';
import 'social_store.dart';

/// Ilustrações locais para a versão alfa. Não representam utilizadores reais.
abstract final class SocialDemoData {
  static const explorers = <DemoExplorer>[
    DemoExplorer(
      id: 'marta',
      name: 'Marta R.',
      initials: 'MR',
      city: 'Lisboa',
      categories: {'Museus', 'Cultura'},
      favoritePlaces: {'Museu da Marioneta'},
      followers: 12,
      following: 8,
      reviews: 3,
    ),
    DemoExplorer(
      id: 'joao',
      name: 'João M.',
      initials: 'JM',
      city: 'Lisboa',
      categories: {'Natureza', 'Monumentos'},
      favoritePlaces: {'Estufa Fria'},
      followers: 18,
      following: 14,
      reviews: 2,
    ),
    DemoExplorer(
      id: 'ines',
      name: 'Inês C.',
      initials: 'IC',
      city: 'Porto',
      categories: {'Restaurantes', 'Cultura'},
      favoritePlaces: {'Casa do Alentejo'},
      followers: 9,
      following: 21,
      reviews: 4,
    ),
  ];

  static const activities = <DemoActivity>[
    DemoActivity(
      id: 'marta-review',
      explorerId: 'marta',
      placeIndex: 1,
      action: 'avaliou um lugar',
      rating: 4.5,
      comment: 'Um museu diferente, com peças que vale a pena descobrir.',
    ),
    DemoActivity(
      id: 'joao-visit',
      explorerId: 'joao',
      placeIndex: 4,
      action: 'marcou um lugar como visitado',
    ),
    DemoActivity(
      id: 'ines-saved',
      explorerId: 'ines',
      placeIndex: 7,
      action: 'guardou um lugar',
    ),
    DemoActivity(
      id: 'marta-added',
      explorerId: 'marta',
      placeIndex: 3,
      action: 'partilhou uma descoberta',
    ),
  ];

  static DemoExplorer explorer(String id) =>
      explorers.firstWhere((item) => item.id == id);

  static List<DemoActivity> activityFor(String explorerId) =>
      activities.where((item) => item.explorerId == explorerId).toList();
}

class DemoActivity {
  const DemoActivity({
    required this.id,
    required this.explorerId,
    required this.placeIndex,
    required this.action,
    this.rating,
    this.comment,
  });

  final String id;
  final String explorerId;
  final int placeIndex;
  final String action;
  final double? rating;
  final String? comment;

  Map<String, dynamic> get place =>
      CuratedPlacesService.lisbonHiddenGems[placeIndex];
}
