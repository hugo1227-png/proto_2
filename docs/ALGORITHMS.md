# Algoritmos e componente matemática

## Afinidade de viagem: Jaccard + Monte Carlo

`server/src/matching.js` normaliza categorias, favoritos, visitas e interesses como conjuntos. J(A,B)=|A∩B|/|A∪B|. Se um conjunto estiver vazio, o critério não é comparável. Pesos: categorias 40, favoritos 25, visitas 20, interesses 15. Renormalizam-se os pesos dos critérios disponíveis.

A cada uma das 1000 simulações seleciona-se uma dimensão com probabilidade proporcional ao peso e realiza-se um ensaio Bernoulli com probabilidade Jaccard dessa dimensão. Afinidade=100×sucessos/1000 (arredondada). A semente deriva do par ordenado de IDs e das similaridades: cálculo simétrico e reproduzível. A percentagem não representa probabilidade de amizade nem previsão científica. Apresenta-se a cobertura de critérios; poucos dados podem inflacionar a afinidade. A pesquisa considera até 100 outras contas aderentes, não é uma ordenação global exaustiva. O cálculo exige consentimento bilateral.

## Haversine

`server/src/geoapify.js`: d=2R asin(sqrt(sin²(Δφ/2)+cosφ1 cosφ2 sin²(Δλ/2))), com ângulos em radianos e R=6371 km. É uma distância em linha reta, não distância por estrada. O Flutter também usa Geolocator na seleção de candidatos.

## Recomendações ponderadas

`server/src/discovery.js` atribui 4 pontos a interesses, 3 a favoritos, 2 a visitas, max(0, rating−3) a avaliações e até 6 pontos por dias de pesquisa por categoria nos últimos 30 dias. `lib/services/discovery_service.dart` calcula R=0,75I+0,25P, sendo I a afinidade de categoria normalizada pelo peso máximo e P=1−clamp(distância/20000,0,1). Sem dados de interesse, prioriza proximidade. Os pesos são heurísticos e carecem de validação com utilizadores.

## Pesquisa contextual e fotografia

`lib/services/context_search.dart`: normalização e regras linguísticas para interpretação de termos, categorias e localidade; não usa modelo generativo. Resultados dependem do catálogo. `server/src/landmarks.js`: reconhecimento por Google Cloud Vision Landmark Detection; confiança do fornecedor, não garantia de identificação. Informação de horários e descrição só quando disponível.

## Filtragem colaborativa por avaliações públicas

`server/src/collaborative.js`: cada vizinho tem pelo menos duas avaliações em comum e diferença média absoluta de notas não superior a 1. Com n notas em comum, s=(1−MAE/4)×n/(n+3). Escolhem-se até 100 vizinhos aderentes à afinidade, excluindo bloqueios em ambas as direções. Para um lugar com k≥2 votos positivos (4 ou 5), C=(Σ sᵤ rᵤ / Σ sᵤ)/5 × min(1,k/4). A penalização para k pequeno reduz a influência de pouca evidência. Não se divulgam as identidades dos avaliadores nem as suas listas privadas. Excluem-se lugares já avaliados, visitados ou guardados pelo utilizador; só lugares num raio de 20 km, até 20 candidatos.

O Flutter combina I (interesse), P (proximidade) e C (sinal colaborativo): R=0,50I+0,25P+0,25C. Sem C, usa-se o algoritmo anterior; sem I mas com C, R=0,75C+0,25P. Sem ambos, proximidade. Os pesos são heurísticos e não representam probabilidades. O algoritmo de Monte Carlo de afinidade entre pessoas continua independente.

## Pesquisa contextual alargada

Categorias explícitas têm prioridade sobre atributos. A pesquisa por chuva recomenda categorias tipicamente interiores (ou espaço marcado interior), não consulta a meteorologia. A pesquisa por preço exige um indicador explícito do catálogo; preço comunitário é uma estimativa declarada, não verificação independente. Uma pesquisa gratuita não inclui lugares meramente económicos. GPS é solicitado quando se escreve “perto de mim”, sem substituir silenciosamente pela cidade manual. Não há pedidos novos de preço ao Google Places nem IA generativa. A ausência de informação pode produzir poucos ou nenhuns resultados.
