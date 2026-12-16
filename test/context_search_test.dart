import 'package:flutter_test/flutter_test.dart';
import 'package:proto_2/services/context_search.dart';

void main() {
  test('interpreta intenção e localização da frase', () {
    final intent = ContextSearch.parse(
      'Sítios românticos em Lisboa com boa vista',
    )!;
    expect(intent.location, 'Lisboa');
    expect(intent.filters, contains('tourism.sights'));
    expect(
      intent.score({'name': 'Miradouro da Senhora do Monte'}),
      greaterThan(0),
    );
  });
  test('nomes específicos mantêm a pesquisa normal', () {
    expect(ContextSearch.parse('Museu da Marioneta'), isNull);
    expect(ContextSearch.parse('Jardim do Torel'), isNull);
    expect(ContextSearch.parse('Torre de Belém'), isNull);
    expect(ContextSearch.parse('Miradouro da Senhora do Monte'), isNull);
  });
  test('ordena pelos dados reais e não apresenta resultados sem relação', () {
    final intent = ContextSearch.parse(
      'Sítios românticos em Lisboa com boa vista',
    )!;
    final ranked = intent.rank([
      {'name': 'Loja de roupa'},
      {'name': 'Miradouro', 'distance': 300},
      {'name': 'Miradouro', 'distance': 100},
    ]);
    expect(ranked.length, 2);
    expect(ranked.first['distance'], 100);
  });
  test('restaurantes económicos e românticos: categoria e preço explícito', () {
    final intent = ContextSearch.parse(
      'Restaurantes económicos e românticos perto de mim',
    )!;
    expect(intent.nearMe, isTrue);
    expect(intent.filters, 'catering.restaurant');
    expect(
      intent.rank([
        {'name': 'Jardim', 'category': 'Jardim', 'fee': 'no'},
        {'name': 'Restaurante sem preço', 'category': 'Restaurante'},
        {
          'name': 'Restaurante caro',
          'category': 'Restaurante',
          'priceLevel': 'PRICE_LEVEL_EXPENSIVE',
        },
        {
          'name': 'Restaurante económico',
          'category': 'Restaurante',
          'priceLevel': 'PRICE_LEVEL_INEXPENSIVE',
          'distance': 200,
        },
      ]).single['name'],
      'Restaurante económico',
    );
  });
  test('chuva interpreta cidade e favorece interiores', () {
    final intent = ContextSearch.parse(
      'O que visitar em Lisboa numa tarde de chuva?',
    )!;
    expect(intent.location, 'Lisboa');
    expect(intent.rain, isTrue);
    expect(
      intent.rank([
        {'name': 'Museu', 'category': 'Museu'},
        {'name': 'Jardim', 'category': 'Natureza'},
        {
          'name': 'Restaurante exterior',
          'category': 'Restaurante',
          'indoor': false,
        },
      ]).single['name'],
      'Museu',
    );
  });
  test('perto de mim ordena primeiro por distância', () {
    final intent = ContextSearch.parse('Restaurantes românticos perto de mim')!;
    expect(
      intent.rank([
        {'name': 'Restaurante romântico', 'distance': 300},
        {'name': 'Restaurante', 'distance': 100},
      ]).first['distance'],
      100,
    );
  });
  test('gratuito não é confundido com económico', () {
    final intent = ContextSearch.parse('Museus gratuitos em Lisboa')!;
    expect(
      intent.rank([
        {'name': 'Museu A', 'priceRange': 'Económico (comunidade)'},
        {'name': 'Museu B', 'priceRange': 'Gratuito (comunidade)'},
      ]).single['name'],
      'Museu B',
    );
  });
}
