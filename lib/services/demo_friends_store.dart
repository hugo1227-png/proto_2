import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'curated_places_service.dart';
import 'profile_service.dart';

const demoMode = bool.fromEnvironment('GUNDUA_DEMO');
const demoEmail = 'demo@gundua.test';

/// The demo network is available only in explicitly enabled builds and after
/// successful sign-in with the dedicated account. It never writes social API data.
Future<bool> isDemoAccount() async {
  if (!demoMode) return false;
  final service = ProfileService();
  if (!await service.isLoggedIn()) return false;
  return (await service.getProfile())['email'] == demoEmail;
}

enum Friendship { friend, incoming, outgoing, suggestion, dismissed }

class DemoPost {
  const DemoPost(
    this.id,
    this.placeIndex,
    this.title,
    this.text,
    this.daysAgo, {
    this.rating,
    this.likes = 0,
  });
  final String id, title, text;
  final int placeIndex, daysAgo, likes;
  final int? rating;
  Map<String, dynamic> get place =>
      CuratedPlacesService.lisbonHiddenGems[placeIndex];
  String get dateLabel => daysAgo == 0
      ? 'Hoje'
      : daysAgo == 1
      ? 'Ontem'
      : 'Há $daysAgo dias';
}

class DemoPerson {
  const DemoPerson(
    this.id,
    this.name,
    this.handle,
    this.city,
    this.bio,
    this.tags,
    this.mutual,
    this.friends,
    this.visits,
    this.posts,
    this.cover,
  );
  final String id, name, handle, city, bio;
  final List<String> tags;
  final int mutual, friends, visits, cover;
  final List<DemoPost> posts;
  String get avatar => 'assets/demo/$id.jpg';
  int get reviews => posts.where((post) => post.rating != null).length;
}

abstract final class DemoNetwork {
  static const me = DemoPerson(
    'demo',
    'Utilizador Demo',
    'gundua.demo',
    'Lisboa',
    'A descobrir Lisboa, um bairro de cada vez. Gosto de sítios com história, boa comida e passeios sem pressa.',
    ['Cultura', 'Museus', 'Gastronomia'],
    0,
    0,
    8,
    [
      DemoPost(
        'demo-1',
        6,
        'Uma pausa no Torel',
        'Um dos meus sítios preferidos para ver Lisboa ao fim da tarde.',
        1,
        rating: 5,
        likes: 8,
      ),
      DemoPost(
        'demo-2',
        4,
        'Um refúgio verde',
        'A Estufa Fria é perfeita para desligar um pouco da cidade.',
        4,
        likes: 5,
      ),
    ],
    0,
  );
  static const people = [
    DemoPerson(
      'marta',
      'Marta Rodrigues',
      'marta.porai',
      'Lisboa',
      'Designer e apaixonada por museus pequenos, cafés tranquilos e fotografia analógica.',
      ['Museus', 'Fotografia', 'Cultura'],
      2,
      24,
      31,
      [
        DemoPost(
          'marta-1',
          1,
          'Um museu cheio de histórias',
          'Adorei descobrir as marionetas de diferentes países. Uma visita curta que vale muito a pena.',
          0,
          rating: 5,
          likes: 12,
        ),
        DemoPost(
          'marta-2',
          0,
          'Arquitetura escondida',
          'O reservatório das Amoreiras surpreendeu-me pela luz e pelo silêncio.',
          5,
          likes: 7,
        ),
      ],
      1,
    ),
    DemoPerson(
      'joao',
      'João Mendes',
      'joaoemrota',
      'Oeiras',
      'Entre trilhos, jardins e uma boa vista. Aos domingos troco o ginásio por caminhadas.',
      ['Natureza', 'Caminhadas', 'Miradouros'],
      2,
      18,
      42,
      [
        DemoPost(
          'joao-1',
          4,
          'Verde no centro da cidade',
          'Levei a máquina fotográfica e perdi a noção do tempo entre as plantas.',
          1,
          rating: 5,
          likes: 14,
        ),
        DemoPost(
          'joao-2',
          5,
          'Domingo nas Necessidades',
          'Um percurso ótimo para passear sem grandes multidões.',
          6,
          likes: 9,
        ),
      ],
      2,
    ),
    DemoPerson(
      'beatriz',
      'Beatriz Almeida',
      'bea.descobre',
      'Lisboa',
      'Estudante de arquitetura. Coleciono mercados, edifícios antigos e restaurantes que me surpreendem.',
      ['Arquitetura', 'Mercados', 'Gastronomia'],
      1,
      21,
      19,
      [
        DemoPost(
          'bea-1',
          2,
          'Achados de sábado',
          'Encontrei postais antigos na Feira da Ladra e fiquei a conversar com os vendedores.',
          2,
          rating: 4,
          likes: 11,
        ),
        DemoPost(
          'bea-2',
          7,
          'Um pátio que não esperava',
          'A Casa do Alentejo tem detalhes lindíssimos. Vale a pena entrar.',
          8,
          likes: 6,
        ),
      ],
      3,
    ),
    DemoPerson(
      'tiago',
      'Tiago Ferreira',
      'tiago.trilhos',
      'Cascais',
      'Exploro a cidade a pé e procuro sempre um sítio novo para fotografar ao pôr do sol.',
      ['Fotografia', 'Natureza', 'Miradouros'],
      2,
      15,
      26,
      [
        DemoPost(
          'tiago-1',
          9,
          'Lisboa vista de cima',
          'Cheguei mesmo antes do pôr do sol. Um miradouro muito sossegado.',
          1,
          rating: 5,
          likes: 16,
        ),
        DemoPost(
          'tiago-2',
          6,
          'Fim de tarde no Torel',
          'Boa vista e espaço para ler um livro.',
          7,
          likes: 4,
        ),
      ],
      2,
    ),
    DemoPerson(
      'ines',
      'Inês Carvalho',
      'ines.a.mesa',
      'Lisboa',
      'Gosto de comida portuguesa, histórias locais e descobrir sítios através de quem lá vive.',
      ['Gastronomia', 'Cultura', 'Mercados'],
      1,
      27,
      24,
      [
        DemoPost(
          'ines-1',
          7,
          'À mesa no Alentejo',
          'O ambiente da Casa do Alentejo é especial. Fiquei com vontade de voltar com amigos.',
          3,
          rating: 4,
          likes: 10,
        ),
        DemoPost(
          'ines-2',
          2,
          'Manhã na Feira da Ladra',
          'Uma ótima forma de começar o sábado e conhecer pessoas.',
          9,
          likes: 7,
        ),
      ],
      1,
    ),
    DemoPerson(
      'daniel',
      'Daniel Monteiro',
      'danielsemmapa',
      'Almada',
      'Divido o tempo entre música, viagens e passeios pela margem sul. Gosto de arte fora dos circuitos habituais.',
      ['Arte', 'Música', 'Museus'],
      1,
      16,
      22,
      [
        DemoPost(
          'daniel-1',
          3,
          'Arte com humor',
          'O Museu Bordalo Pinheiro tem peças incríveis e uma personalidade muito própria.',
          2,
          rating: 5,
          likes: 13,
        ),
        DemoPost(
          'daniel-2',
          1,
          'Uma descoberta em Santos',
          'Um museu que não conhecia, apesar de passar muitas vezes por aqui.',
          10,
          likes: 6,
        ),
      ],
      3,
    ),
    DemoPerson(
      'sofia',
      'Sofia Martins',
      'sofia.lx',
      'Lisboa',
      'De Braga para Lisboa. Nos tempos livres procuro jardins, exposições e lugares para desenhar.',
      ['Natureza', 'Arte', 'Cultura'],
      0,
      12,
      17,
      [
        DemoPost(
          'sofia-1',
          8,
          'Uma manhã em Belém',
          'O Jardim Botânico Tropical foi o cenário perfeito para desenhar e tirar fotografias.',
          4,
          rating: 5,
          likes: 9,
        ),
        DemoPost(
          'sofia-2',
          5,
          'Um jardim para descobrir',
          'Gostei sobretudo dos recantos tranquilos e das árvores enormes.',
          11,
          likes: 5,
        ),
      ],
      0,
    ),
  ];
}

class DemoFriendsStore extends ChangeNotifier {
  DemoFriendsStore();
  static final instance = DemoFriendsStore();
  static const _key = 'gundua_demo_friends_v2';
  static const _initial = {
    'marta': Friendship.friend,
    'joao': Friendship.friend,
    'beatriz': Friendship.friend,
    'tiago': Friendship.incoming,
    'ines': Friendship.incoming,
    'daniel': Friendship.outgoing,
    'sofia': Friendship.suggestion,
  };
  final Map<String, Friendship> _states = Map.of(_initial);
  final Set<String> _likes = {};
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  bool ready = false;
  Friendship status(String id) => _states[id] ?? Friendship.suggestion;
  int count(Friendship state) =>
      DemoNetwork.people.where((p) => status(p.id) == state).length;
  bool liked(String id) => _likes.contains(id);
  List<DemoPerson> visible(int tab, String query) {
    final needle = normalize(query.trim());
    return DemoNetwork.people.where((person) {
      final state = status(person.id);
      final inTab = switch (tab) {
        0 => state == Friendship.friend,
        1 => state == Friendship.incoming,
        _ => state == Friendship.suggestion || state == Friendship.outgoing,
      };
      return inTab &&
          normalize('${person.name} ${person.handle} ${person.tags.join(' ')}')
              .contains(needle);
    }).toList();
  }

  static String normalize(String value) {
    const from = 'áàãâäéèêëíìîïóòõôöúùûüç';
    const to = 'aaaaaeeeeiiiiooooouuuuc';
    var result = value.toLowerCase();
    for (var i = 0; i < from.length; i++) {
      result = result.replaceAll(from[i], to[i]);
    }
    return result;
  }

  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonDecode(prefs.getString(_key) ?? '{}') as Map;
      final saved = raw['states'];
      if (saved is Map) {
        for (final id in _initial.keys) {
          for (final state in Friendship.values) {
            if (saved[id] == state.name) _states[id] = state;
          }
        }
      }
      final likes = raw['likes'];
      if (likes is List) _likes.addAll(likes.whereType<String>());
    } catch (_) {
      /* defaults remain usable if preferences are unavailable */
    }
    ready = true;
    notifyListeners();
  }

  bool change(String id, Friendship next) {
    if (!ready || !_initial.containsKey(id)) return false;
    final current = status(id);
    final allowed = switch (current) {
      Friendship.friend => next == Friendship.suggestion,
      Friendship.incoming =>
        next == Friendship.friend || next == Friendship.dismissed,
      Friendship.outgoing => next == Friendship.suggestion,
      Friendship.suggestion => next == Friendship.outgoing,
      Friendship.dismissed => false,
    };
    if (!allowed) return false;
    _states[id] = next;
    notifyListeners();
    _save();
    return true;
  }

  void toggleLike(String id) {
    if (!ready) return;
    if (!_likes.add(id)) _likes.remove(id);
    notifyListeners();
    _save();
  }

  void reset() {
    if (!ready) return;
    _states
      ..clear()
      ..addAll(_initial);
    _likes.clear();
    notifyListeners();
    _save();
  }

  void _save() {
    final raw = jsonEncode({
      'states': _states.map((k, v) => MapEntry(k, v.name)),
      'likes': _likes.toList(),
    });
    _writes = _writes.then((_) async {
      try {
        await (await SharedPreferences.getInstance()).setString(_key, raw);
      } catch (_) {
        /* current in-memory session remains functional */
      }
    });
  }

  Future<void> get saved => _writes;
}
