#!/usr/bin/env python3
"""Configure restricted client keys locally. Run from any directory."""
import getpass
import re
from pathlib import Path
from urllib.parse import urlencode

ROOT = Path(__file__).resolve().parents[1]

def key(prompt):
    value = getpass.getpass(prompt).strip()
    if value and not re.fullmatch(r'[A-Za-z0-9_-]{20,100}', value):
        raise SystemExit('Formato de chave inválido.')
    return value

web = key('Chave Maps JavaScript API (Enter para manter): ')
if web:
    url = 'https://maps.googleapis.com/maps/api/js?' + urlencode({'key': web, 'v':'quarterly', 'language':'pt', 'region':'PT'})
    from json import dumps
    (ROOT/'web/maps-config.js').write_text('window.gunduaLoadMaps(' + dumps(url) + ');\n')
    print('Web configurada.')
ios = key('Chave Maps SDK for iOS (Enter para manter): ')
if ios:
    (ROOT/'ios/Flutter/MapsSecrets.xcconfig').write_text('GUNDUA_MAPS_IOS_KEY = '+ios+'\n')
    print('iOS configurado.')
print('Usa --dart-define=GUNDUA_GOOGLE_MAPS=true para ativar o mapa.')
