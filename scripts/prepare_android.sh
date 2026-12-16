#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ ! -d android ]; then
  temp=$(mktemp -d)
  trap 'rm -rf "$temp"' EXIT
  flutter create --platforms=android --org com.example --project-name proto_2 --no-pub "$temp/proto_2"
  cp -R "$temp/proto_2/android" ./android
fi
python3 - <<'PY'
from pathlib import Path
p=Path('android/app/src/main/AndroidManifest.xml')
s=p.read_text()
for perm in ['INTERNET','POST_NOTIFICATIONS','ACCESS_COARSE_LOCATION','ACCESS_FINE_LOCATION']:
    if 'android.permission.'+perm not in s:
        idx=s.index('<application')
        s=s[:idx]+f'<uses-permission android:name="android.permission.{perm}" />\n    '+s[idx:]
s=s.replace('android:label="proto_2"','android:label="GUNDUA"')
p.write_text(s)
PY
echo 'Android preparado. Configura Firebase e a chave Google Maps segundo PERSONALIZACAO_PUSH.md.'
