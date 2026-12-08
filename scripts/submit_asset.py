"""Example automated client using only Python's standard library."""
import argparse
import json
import getpass
import os
from http.cookiejar import CookieJar
import mimetypes
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, build_opener, HTTPCookieProcessor
from uuid import uuid4


def authenticate(base_url):
    username = os.environ.get('WAREHOUSE_USERNAME') or input('Warehouse username: ')
    password = os.environ.get('WAREHOUSE_PASSWORD') or getpass.getpass('Warehouse password: ')
    opener = build_opener(HTTPCookieProcessor(CookieJar()))
    request = Request(f'{base_url.rstrip("/")}/api/auth/login',
                      data=json.dumps({'username': username, 'password': password}).encode(),
                      headers={'Content-Type': 'application/json', 'X-Warehouse-Request': 'true'}, method='POST')
    with opener.open(request, timeout=30) as response:
        csrf = json.load(response)['csrfToken']
    return opener, csrf


def submit(base_url, asset_id, category, photo_path, source='automated', auth=None):
    opener, csrf = auth or authenticate(base_url)
    photo = Path(photo_path)
    boundary = f'zeelinks-{uuid4().hex}'
    parts = []
    for name, value in [('assetId', asset_id), ('category', category), ('source', source)]:
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode())
    content_type = mimetypes.guess_type(photo.name)[0] or 'application/octet-stream'
    parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="photo"; filename="asset-photo"\r\nContent-Type: {content_type}\r\n\r\n'.encode())
    parts.extend([photo.read_bytes(), f'\r\n--{boundary}--\r\n'.encode()])
    request = Request(f'{base_url.rstrip("/")}/api/assets', data=b''.join(parts), headers={'Content-Type': f'multipart/form-data; boundary={boundary}', 'X-CSRF-Token': csrf}, method='POST')
    with opener.open(request, timeout=30) as response:
        return json.load(response)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description='Submit an asset from an automated source.')
    parser.add_argument('--url', default='http://127.0.0.1:3001')
    parser.add_argument('--id', required=True)
    parser.add_argument('--category', required=True)
    parser.add_argument('--photo', type=Path, required=True)
    args = parser.parse_args()
    try:
        print(json.dumps(submit(args.url, args.id, args.category, args.photo), indent=2))
    except HTTPError as error:
        parser.exit(1, f'API error {error.code}: {error.read().decode()}\n')
    except (URLError, OSError) as error:
        parser.exit(1, f'Could not submit asset: {error}\n')
