"""Bundle icons from providers' own websites. Requires Pillow."""
import concurrent.futures
import hashlib
import io
import json
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin
from urllib.request import Request, urlopen
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PATH = ROOT / 'assets/catalog/providers.json'
OUT = ROOT / 'assets/providers'

class Icons(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []
    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'link' and 'icon' in attrs.get('rel', '').lower() and attrs.get('href'):
            self.links.append(attrs['href'])

def get(url):
    req = Request(url, headers={'User-Agent': 'Mozilla/5.0 (compatible; PocheNette catalog)'})
    with urlopen(req, timeout=12) as response:
        return response.read(2_000_000), response.url

def download(row):
    if row.get('logo'):
        return row
    website = row['website']
    candidates = []
    try:
        page, base = get(website)
        icons = Icons()
        icons.feed(page.decode('utf-8', errors='replace'))
        candidates.extend(urljoin(base, link) for link in icons.links)
    except Exception:
        pass
    candidates.extend(urljoin(website, p) for p in ['/apple-touch-icon.png', '/favicon.ico'])
    for url in dict.fromkeys(candidates):
        try:
            blob, actual = get(url)
            img = Image.open(io.BytesIO(blob))
            if min(img.size) < 16:
                continue
            img = img.convert('RGBA')
            img.thumbnail((128, 128))
            name = 'catalog_' + row['id']
            dest = OUT / f'{name}.png'
            img.save(dest)
            row['logo'] = name
            row['logoSource'] = actual
            row['logoSha256'] = hashlib.sha256(dest.read_bytes()).hexdigest()
            break
        except Exception:
            continue
    return row

if __name__ == '__main__':
    rows = json.loads(PATH.read_text())
    with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
        result = list(pool.map(download, rows))
    PATH.write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n')
    print(f"{sum(bool(r.get('logo')) for r in result)} / {len(result)} providers with bundled icons")
