"""Smoke-test the built image in CI; requires Docker and uses an isolated store."""
import json
import re
import subprocess
import time
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

name = 'zeelinks-container-check'
base_url = 'http://127.0.0.1:3102'
# Test-only credentials; the container is removed at the end of the check.
credentials = {'username': 'ci-operator', 'password': 'ci-warehouse-password'}
subprocess.run([
    'docker', 'run', '--detach', '--name', name, '-p', '127.0.0.1:3102:3102',
    '-e', 'PORT=3102', '-e', f'AUTH_BOOTSTRAP_USERNAME={credentials["username"]}',
    '-e', f'AUTH_BOOTSTRAP_PASSWORD={credentials["password"]}', 'zeelinks-ci',
], check=True, stdout=subprocess.DEVNULL)
try:
    deadline = time.monotonic() + 30
    while True:
        try:
            with urlopen(f'{base_url}/api/health', timeout=1) as response:
                assert json.load(response) == {'status': 'ok'}
            break
        except (URLError, OSError):
            if time.monotonic() >= deadline:
                raise RuntimeError('Container health check timed out')
            time.sleep(0.25)
    with urlopen(base_url, timeout=5) as response:
        html = response.read().decode()
        assert '<div id="root">' in html
        bundle = re.search(r'src="(/assets/[^\"]+\.js)"', html).group(1)
    with urlopen(f'{base_url}{bundle}', timeout=5) as response:
        assert response.status == 200
        assert 'javascript' in response.headers['Content-Type']
    request = Request(f'{base_url}/api/auth/login', data=json.dumps(credentials).encode(),
                      headers={'Content-Type': 'application/json', 'X-Warehouse-Request': 'true'})
    with urlopen(request, timeout=5) as response:
        assert json.load(response)['username'] == credentials['username']
        assert 'warehouse_session=' in response.headers['Set-Cookie']
    try:
        urlopen(f'{base_url}/api/assets', timeout=5)
        raise AssertionError('Asset API must require login')
    except HTTPError as error:
        assert error.code == 401
    print('Container frontend, assigned port, health, and authentication checks passed.')
except Exception:
    subprocess.run(['docker', 'logs', name], check=False)
    raise
finally:
    subprocess.run(['docker', 'rm', '--force', name], check=True, stdout=subprocess.DEVNULL)
