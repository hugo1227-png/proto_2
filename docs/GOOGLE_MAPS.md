# GUNDUA — Google Maps

## O que mudou

`nearby_map_screen.dart` utiliza agora `google_maps_flutter` em vez de `flutter_map`. O mapa tem marcadores por categoria, agrupamento, pesquisa explícita numa nova zona, filtros, vista de satélite, GPS a pedido, lista alternativa e cartões inferiores sincronizados. Os cartões mostram fotografias existentes no catálogo, quando disponíveis; sem fotografia é apresentado o ícone da categoria. As distâncias são em linha reta a partir do centro da última pesquisa, não percursos rodoviários.

A opção Para ti utiliza os pesos individuais e, se disponíveis, os sinais colaborativos já existentes, apenas sobre candidatos presentes no mapa. A classificação de preço e a avaliação dependem de informação disponível; lugares sem dados não são considerados baratos nem bem avaliados. Não existe navegação turn-by-turn.

## Configuração da chave Web (Chrome e Safari no iPhone)

1. Na Google Cloud Console, seleciona um projeto com faturação ativa e ativa **Maps JavaScript API**: https://console.cloud.google.com/apis/library/maps-backend.googleapis.com
2. Em Credenciais (https://console.cloud.google.com/apis/credentials), cria uma chave **separada da chave do servidor**. Restringe a chave à Maps JavaScript API e a Websites. Para desenvolvimento, permite `http://localhost:5001/*` e, se usado, `http://127.0.0.1:5001/*`. Para iPhone via HTTPS, permite o domínio HTTPS autorizado. Se o túnel tiver um novo domínio, atualiza a restrição.
3. Na raiz `proto_2`, corre `python3 scripts/configure_maps.py`. Cola a chave Web no primeiro pedido (não aparece no terminal) e pressiona Enter; no segundo pedido, pressiona Enter se não fores compilar iOS nativo. O script gera `web/maps-config.js`, excluído pelo `.gitignore`. Não partilhes a chave nem a uses para APIs de servidor. Chaves Web são visíveis no navegador; a proteção é feita pelas restrições. Não uses uma chave de servidor no navegador.
4. Executa `flutter pub get` para resolver as dependências e regenerar o `pubspec.lock`. O lock distribuído ainda é o da versão anterior porque o Flutter SDK não estava disponível durante esta edição.
5. Inicia o backend normalmente (`cd server`, mantém o `.env`, `npm install`, `PORT=3010 npm start`). Confirma `http://localhost:3010/api/v1/health`.
6. Na raiz, inicia:

```bash
flutter analyze
flutter test
flutter run -d chrome --web-port 5001 \
  --dart-define=GUNDUA_GOOGLE_MAPS=true \
  --dart-define=GUNDUA_API_URL=http://localhost:3010/api/v1 \
  --dart-define=GUNDUA_PLACES_PROXY_URL=http://localhost:3010/api/v1/places/google/nearby
```

Sem o `dart-define` do mapa, a página mostra a lista de lugares e não tenta iniciar o SDK. Se o mapa não carregar com a chave ativa, usa o botão Lista. Confirma o estado da faturação, a API, as restrições de domínio e os erros na consola do browser. Configura quotas e alertas de custos no Google Cloud. Uma chave de Maps não ativa automaticamente Places ou Vision.

## iPhone em Safari (HTTPS)

Usa a mesma chave Web, com o domínio autorizado. Na raiz:

```bash
flutter build web --release \
  --dart-define=GUNDUA_GOOGLE_MAPS=true \
  --dart-define=GUNDUA_API_URL=/api/v1 \
  --dart-define=GUNDUA_PLACES_PROXY_URL=/api/v1/places/google/nearby
cd server
PORT=3010 FLUTTER_WEB_DIR="$(cd ../build/web && pwd)" npm start
```

Acede pelo teu endereço HTTPS de teste (por exemplo, um túnel autorizado). Se usares Cloudflare Tunnel, executa `cloudflared tunnel --url http://localhost:3010` noutro terminal e restringe a chave ao domínio atribuído. O GPS necessita de HTTPS fora de localhost e de permissão do utilizador. Não exponhas o servidor de desenvolvimento como serviço de produção.

## iOS nativo

Ativa Maps SDK for iOS, cria uma chave diferente restrita a esse SDK e ao bundle ID da aplicação (no projeto atual `com.example.proto2`, confirma em Xcode). Executa novamente `python3 scripts/configure_maps.py` e indica a chave iOS no segundo pedido. O script cria `ios/Flutter/MapsSecrets.xcconfig`, ignorado pelo Git, que é incluído nas configurações Debug/Release. O AppDelegate fornece a chave ao SDK antes do registo dos plugins. É necessário o ambiente de compilação iOS e o SDK Google Maps compatíveis (mínimo iOS 15 no projeto). Executa com `--dart-define=GUNDUA_GOOGLE_MAPS=true` e um endpoint HTTPS acessível pelo dispositivo. Android não está configurado neste projeto; macOS/Windows nativos usam a lista.

## Origem dos dados e EEE

A cartografia é Google Maps; os marcadores e cartões utilizam Geoapify/OSM, o catálogo independente incluído em `server/seed/lisbon.json` e contribuições efetivamente registadas na tabela `community_places`. O parâmetro `map_catalog=1` de `/api/v1/geo/nearby` impede a leitura do catálogo genérico que pode conter dados anteriormente obtidos de Google Places. Não se adicionam candidatos externos a partir da resposta colaborativa; utilizam-se somente pontuações de IDs já presentes no mapa. Os termos EEE do Google Places restringem a apresentação de conteúdo Places com mapas; uma integração futura de conteúdo Places deverá avaliar o Places UI Kit e os termos aplicáveis. Esta alteração não certifica o restante projeto em matéria de licenciamento ou privacidade. As atribuições do Google Maps permanecem visíveis; Geoapify/OSM são creditados separadamente. Verifica as condições e quotas de ambos os fornecedores antes de publicação.

Referências:
- https://developers.google.com/maps/flutter-package/config
- https://developers.google.com/maps/comms/eea/places
- https://pub.dev/packages/google_maps_flutter
- https://pub.dev/packages/google_maps_flutter_web
- https://www.geoapify.com/terms-and-conditions/
- https://www.openstreetmap.org/copyright

## Validação

Sem nova migração MySQL (mantêm-se 24 tabelas). Foram executados os testes Node.js com base simulada: 62 aprovados, incluindo dois testes adicionais do catálogo independente. Não foi possível executar Flutter ou testar o SDK Google Maps com chave real, MySQL real ou GPS físico.

Testar no Mac: (1) ativar o mapa e centrar a cidade escolhida; (2) arrastar e pesquisar nova zona; (3) abrir cartão através do marcador e deslizar os cartões; (4) verificar agrupamentos, filtros, satélite e GPS; (5) guardar um lugar e confirmar nos Favoritos; (6) publicar um lugar e encontrá-lo no mapa com outra conta; (7) testar Para ti com histórico suficiente; (8) testar Safari HTTPS; (9) testar a lista sem chave e erro de conexão; (10) confirmar que dados Google Places não aparecem nos cartões do mapa.
