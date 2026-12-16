/// Interpretação local de frases em português. Atributos não confirmados não
/// são inventados; preço económico exige um indicador de preço explícito.
class ContextSearch {
  const ContextSearch(
    this.location,
    this.filters,
    this.terms, {
    this.budget = false,
    this.rain = false,
    this.nearMe = false,
    this.romantic = false,
    this.view = false,
    this.freeOnly = false,
  });
  final String? location;
  final String filters;
  final List<String> terms;
  final bool budget, rain, nearMe, romantic, view, freeOnly;

  static String normalize(String s) {
    const from = 'áàâãäéêèíìóôõòúùüç';
    const to = 'aaaaaeeeiioooouuuc';
    s = s.toLowerCase();
    for (var i = 0; i < from.length; i++) {
      s = s.replaceAll(from[i], to[i]);
    }
    return s;
  }

  static ContextSearch? parse(String query) {
    final q = normalize(query.trim());
    bool has(String pattern) => RegExp(pattern).hasMatch(q);
    final budget = has(
      r'\b(economicos?|economicas?|baratos?|baratas?|baixo custo|precos? baixos?|acessiveis|gratis|gratuitos?|gratuitas?)\b',
    );
    final free = has(r'\b(gratis|gratuitos?|gratuitas?)\b');
    final rain = has(
      r'\b(chuva|chover|chuvosos?|chuvosas?|interior|cobertos?|cobertas?)\b',
    );
    final near = has(
      r'\b(perto de mim|a minha volta|nas minhas proximidades|aqui perto)\b',
    );
    final romantic = has(r'\b(romantic[oa]s?|encontro romantico)\b');
    final view = has(
      r'\b(boa vista|vista panoramica|miradouros|miradouro\s+(?:em|no|na)|por do sol|panoramica)\b',
    );
    final cats = <String>{};
    final words = <String>{};
    void add(String pattern, List<String> filters, List<String> terms) {
      if (has(pattern)) {
        cats.addAll(filters);
        words.addAll(terms);
      }
    }

    // Categorias explícitas têm precedência sobre atributos subjetivos.
    add(
      r'\b(restaurantes?|comer|jantar|almocar)\b',
      ['catering.restaurant'],
      ['restaur', 'catering'],
    );
    add(
      r'\b(museus?|exposicoes|galerias?)\b',
      ['entertainment.museum', 'entertainment.culture'],
      ['museu', 'museum', 'galeria', 'gallery', 'exposic'],
    );
    add(
      r'\b(jardins?|parques?|natureza|ar livre)\b',
      ['leisure.park', 'natural'],
      ['jardim', 'parque', 'natureza', 'park', 'natural'],
    );
    add(r'\b(praias?|mar)\b', ['beach'], ['praia', 'beach']);
    add(
      r'\b(monumentos?|patrimonio|historicos?)\b',
      ['tourism.sights'],
      ['monumento', 'patrimonio', 'sights', 'histor'],
    );
    final contextual =
        budget ||
        rain ||
        near ||
        romantic ||
        view ||
        has(
          r'\b(tranquil[oa]s?|ar livre|comer|jantar|almocar|sitios|lugares|exposicoes|o que visitar)\b',
        );
    final categoryPhrase =
        has(
          r'^(?:museus|restaurantes|monumentos|praias|jardins|parques|miradouros)\b',
        ) ||
        has(
          r'^(?:museu|restaurante|monumento|praia|jardim|parque|miradouro)\s+(?:em|no|na)\b',
        );
    if (q.split(RegExp(r'\s+')).length < 2 ||
        (!contextual && !categoryPhrase)) {
      return null;
    }
    if (cats.isEmpty) {
      if (rain) {
        cats.addAll([
          'entertainment.museum',
          'entertainment.culture',
          'entertainment.cinema',
          'catering.restaurant',
        ]);
        words.addAll([
          'museu',
          'museum',
          'galeria',
          'gallery',
          'cinema',
          'teatro',
          'theatre',
          'restaur',
          'catering',
        ]);
      } else if (romantic || view) {
        cats.addAll(['tourism.sights', 'leisure.park']);
        words.addAll([
          'miradouro',
          'viewpoint',
          'vista',
          'panoram',
          'jardim',
          'parque',
          'sights',
          'park',
        ]);
      } else if (has(r'\btranquil[oa]s?\b')) {
        cats.addAll(['leisure.park', 'natural']);
        words.addAll(['jardim', 'parque', 'park', 'natural', 'natureza']);
      } else if (budget || near || has(r'\b(o que visitar|sitios|lugares)\b')) {
        cats.addAll([
          'tourism.sights',
          'entertainment.museum',
          'entertainment.culture',
          'leisure.park',
          'catering.restaurant',
        ]);
        words.addAll([
          'sights',
          'monumento',
          'museu',
          'museum',
          'cultura',
          'jardim',
          'parque',
          'park',
          'restaur',
          'catering',
          'miradouro',
        ]);
      }
    }
    if (cats.isEmpty) return null;
    final match = RegExp(
      r'\b(?:em|no|na)\s+(.+?)(?:\s+(?:com|para|perto|que|onde|numa?|durante|quando|à|ao|de\s+chuva|de\s+tarde)\b|[?,.!]|$)',
      caseSensitive: false,
    ).firstMatch(query);
    final location = match?.group(1)?.trim();
    return ContextSearch(
      location,
      cats.join(','),
      words.toList(),
      budget: budget,
      rain: rain,
      nearMe: near && location == null,
      romantic: romantic,
      view: view,
      freeOnly: free,
    );
  }

  static String _categoryText(Map<String, dynamic> p) => normalize(
    [p['category'], p['categoryLabel'], p['categories'], p['name']].join(' '),
  );
  static bool hasLowPrice(Map<String, dynamic> p, {bool freeOnly = false}) {
    final raw =
        p['priceLevel'] ??
        p['price_level'] ??
        p['priceRange'] ??
        p['price_range'];
    if (raw is num) return raw == 0 || (!freeOnly && raw == 1);
    final price = normalize(raw?.toString().trim() ?? '');
    if ([
      'price_level_free',
      'free',
      'gratis',
      'gratuito',
      'gratuito (comunidade)',
      '0',
    ].contains(price)) {
      return true;
    }
    if (!freeOnly &&
        [
          'price_level_inexpensive',
          'inexpensive',
          'cheap',
          'economico',
          'economico (comunidade)',
          'barato',
          '1',
          '€',
          r'$',
        ].contains(price)) {
      return true;
    }
    final restaurant =
        _categoryText(p).contains('restaur') ||
        _categoryText(p).contains('catering');
    final fee = normalize((p['admission_fee'] ?? p['fee'] ?? '').toString());
    return !restaurant &&
        ['no', 'false', 'free', 'gratis', 'gratuito', '0'].contains(fee);
  }

  int score(Map<String, dynamic> place) {
    final category = _categoryText(place);
    final content = normalize(
      [category, place['description'], place['cuisine']].join(' '),
    );
    final base = terms.where(category.contains).length;
    if (base == 0 || (budget && !hasLowPrice(place, freeOnly: freeOnly))) {
      return 0;
    }
    if (rain) {
      final indoor = normalize((place['indoor'] ?? '').toString());
      if (['false', 'no', 'outdoor'].contains(indoor)) return 0;
      if (!['true', 'yes', 'indoor'].contains(indoor) &&
          !RegExp(
            r'museu|museum|galeria|gallery|cinema|teatro|theatre|restaur|catering',
          ).hasMatch(category)) {
        return 0;
      }
    }
    var result = base;
    if (view &&
        RegExp(r'miradouro|viewpoint|vista|panoram').hasMatch(content)) {
      result += 5;
    }
    if (romantic &&
        RegExp(r'romantic|tranquil|jardim|garden|miradouro|viewpoint')
            .hasMatch(content)) {
      result += 2;
    }
    return result;
  }

  List<Map<String, dynamic>> rank(List<Map<String, dynamic>> places) {
    final results = places.where((p) => score(p) > 0).toList();
    double distance(Map<String, dynamic> p) => (p['distance'] is num)
        ? (p['distance'] as num).toDouble()
        : double.infinity;
    results.sort((a, b) {
      if (nearMe) {
        final nearest = distance(a).compareTo(distance(b));
        if (nearest != 0) return nearest;
      }
      final byScore = score(b).compareTo(score(a));
      return byScore != 0 ? byScore : distance(a).compareTo(distance(b));
    });
    return results;
  }

  String get explanation => [
    if (nearMe) 'Ordenado pela distância ao GPS.',
    if (budget)
      (freeOnly
          ? 'Só lugares com indicação de gratuitidade.'
          : 'Só lugares com indicação de preço económico/gratuito. O preço pode ser uma estimativa da comunidade; confirma o valor final.'),
    if (rain) 'Sugestões de espaços habitualmente interiores; confirma as condições e horários.',
    if (romantic || view)
      'Ambiente e vista são sugestões com base na informação disponível.',
    if (!nearMe && !budget && !rain && !romantic && !view)
      'Sugestões relacionadas com a frase e a localização.',
  ].join(' ');
}
