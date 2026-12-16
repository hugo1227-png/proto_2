#!/usr/bin/env bash
# Runs on the developer's machine; no credentials are embedded or uploaded.
set -euo pipefail
cd "$(dirname "$0")/.."
target="${1:-web}"
if ! command -v flutter >/dev/null 2>&1; then
  echo 'ERRO: Flutter SDK indisponível. Instala/ativa a versão compatível com pubspec.yaml.' >&2
  exit 127
fi
case "$target" in web|ios|android) ;; *) echo 'Uso: bash scripts/validate_flutter.sh [web|ios|android]' >&2; exit 2;; esac
api="${GUNDUA_API_URL:-http://localhost:3010/api/v1}"
proxy="${GUNDUA_PLACES_PROXY_URL:-$api/places/google/nearby}"
if [ "$target" != web ] && [[ "$api" != https://* ]]; then
  echo 'Para testar nativamente usa GUNDUA_API_URL=https://.../api/v1 (servidor de teste).' >&2; exit 2
fi
if [ "$target" = ios ] && [ "$(uname -s)" != Darwin ]; then
  echo 'iOS requer macOS e Xcode.' >&2; exit 2
fi
if [ "$target" = android ] && [ ! -d android ]; then
  echo 'Android ainda não preparado. Consulta PERSONALIZACAO_PUSH.md e scripts/prepare_android.sh.' >&2; exit 2
fi
flutter --version
flutter pub get
flutter analyze lib test
flutter test
flags=("--dart-define=GUNDUA_GOOGLE_MAPS=${GUNDUA_GOOGLE_MAPS:-true}" "--dart-define=GUNDUA_API_URL=$api" "--dart-define=GUNDUA_PLACES_PROXY_URL=$proxy")
case "$target" in
 web) flutter build web --release "${flags[@]}";;
 ios) flutter build ios --release --no-codesign "${flags[@]}";;
 android) flutter build apk --release "${flags[@]}";;
esac
printf '\nCompilação %s concluída. A compilação não substitui testes num dispositivo físico.\n' "$target"
flutter devices
