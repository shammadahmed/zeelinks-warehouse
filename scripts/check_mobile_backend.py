"""Exercise the Flutter REST client against an isolated local FastAPI server."""
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from urllib.error import URLError
from urllib.request import urlopen

root = Path(__file__).resolve().parent.parent
flutter = os.environ.get('ZEELINKS_FLUTTER', 'flutter')
port = int(os.environ.get('ZEELINKS_MOBILE_TEST_PORT', '3103'))
base = f'http://127.0.0.1:{port}'
with tempfile.TemporaryDirectory(prefix='zeelinks-mobile-backend-') as directory:
    env = {**os.environ, 'DATA_DIR': directory, 'AUTH_BOOTSTRAP_USERNAME': 'mobile-test',
           'AUTH_BOOTSTRAP_PASSWORD': 'mobile-test-password', 'AUTH_COOKIE_SECURE': 'false'}
    server = subprocess.Popen([sys.executable, '-m', 'uvicorn', 'server.app:app', '--host', '127.0.0.1', '--port', str(port)], cwd=root, env=env)
    try:
        deadline = time.monotonic() + 30
        while True:
            if server.poll() is not None:
                raise RuntimeError('Integration backend exited during startup')
            try:
                with urlopen(f'{base}/api/health', timeout=1) as response:
                    if response.status == 200:
                        break
            except (URLError, OSError):
                if time.monotonic() >= deadline:
                    raise RuntimeError('Integration backend did not start')
                time.sleep(0.1)
        subprocess.run([flutter, '--no-version-check', 'test', '--no-pub',
                        f'--dart-define=INTEGRATION_BASE_URL={base}', 'test/backend_integration_test.dart'],
                       cwd=root / 'mobile', check=True)
    finally:
        server.terminate()
        try:
            server.wait(timeout=5)
        except subprocess.TimeoutExpired:
            server.kill()
            server.wait()
