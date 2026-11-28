"""Rebuild bundled reference data from ISO country codes and Unicode CLDR."""
import hashlib
import json
from pathlib import Path
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / 'assets/catalog'
AS_OF = '2026-11-26'
SOURCES = {
    'mappings': ('unicode-org/cldr-json', 'cldr-json/cldr-core/supplemental/codeMappings.json'),
    'aliases': ('unicode-org/cldr-json', 'cldr-json/cldr-core/supplemental/aliases.json'),
    'territories': ('unicode-org/cldr-json', 'cldr-json/cldr-core/supplemental/territoryInfo.json'),
    'currencyData': ('unicode-org/cldr-json', 'cldr-json/cldr-core/supplemental/currencyData.json'),
    'fr': ('unicode-org/cldr-json', 'cldr-json/cldr-localenames-full/main/fr/territories.json'),
    'en': ('unicode-org/cldr-json', 'cldr-json/cldr-localenames-full/main/en/territories.json'),
    'es': ('unicode-org/cldr-json', 'cldr-json/cldr-localenames-full/main/es/territories.json'),
    'pt': ('unicode-org/cldr-json', 'cldr-json/cldr-localenames-full/main/pt/territories.json'),
    'ar': ('unicode-org/cldr-json', 'cldr-json/cldr-localenames-full/main/ar/territories.json'),
    'sw': ('unicode-org/cldr-json', 'cldr-json/cldr-localenames-full/main/sw/territories.json'),
}

def fetch(url):
    request = urllib.request.Request(url, headers={'User-Agent': 'PocheNette-catalog/1.0'})
    return urllib.request.urlopen(request, timeout=45).read()


def main():
    manifest = {'asOf': AS_OF, 'sources': {}}
    revisions = {}
    raw = {}
    for key, (repo, path) in SOURCES.items():
        if repo not in revisions:
            revisions[repo] = json.loads(fetch(f'https://api.github.com/repos/{repo}/commits/HEAD'))['sha']
        url = f'https://raw.githubusercontent.com/{repo}/{revisions[repo]}/{path}'
        content = fetch(url)
        raw[key] = content
        manifest['sources'][key] = {'url': url, 'sha256': hashlib.sha256(content).hexdigest()}
    data = json.loads(raw['currencyData'])['supplemental']['currencyData']
    names = {lang: json.loads(raw[lang])['main'][lang]['localeDisplayNames']['territories'] for lang in ['fr', 'en', 'es', 'pt', 'ar', 'sw']}
    currencies = {}
    countries = []
    mappings = json.loads(raw['mappings'])['supplemental']['codeMappings']
    aliases = json.loads(raw['aliases'])['supplemental']['metadata']['alias']['territoryAlias']
    territories = json.loads(raw['territories'])['supplemental']['territoryInfo']
    for code, mapping in mappings.items():
        if len(code) != 2 or code in aliases or '_numeric' not in mapping or int(mapping['_numeric']) >= 900:
            continue
        active = []
        for entry in data['region'].get(code, []):
            for currency, period in entry.items():
                if period.get('_tender') == 'false' or period.get('_from', '') > AS_OF or period.get('_to', '9999-12-31') < AS_OF:
                    continue
                active.append(currency)
                fraction = data['fractions'].get(currency, data['fractions']['DEFAULT'])
                currencies[currency] = {'code': currency, 'digits': int(fraction['_digits'])}
        countries.append({'code': code, 'names': {lang: names[lang][code] for lang in names},
                          'currencies': list(dict.fromkeys(active)), 'languages': list(territories.get(code, {}).get('languagePopulation', {}))})
    DEST.mkdir(parents=True, exist_ok=True)
    for name, value in [('countries', sorted(countries, key=lambda c:c['code'])), ('currencies', sorted(currencies.values(), key=lambda c:c['code'])), ('provenance', manifest)]:
        (DEST / f'{name}.json').write_text(json.dumps(value, ensure_ascii=False, indent=2)+'\n')
    print(f'{len(countries)} countries and territories, {len(currencies)} currencies')

if __name__ == '__main__':
    main()
