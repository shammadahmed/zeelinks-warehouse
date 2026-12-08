import time

import pytest
from fastapi.testclient import TestClient

from server.app import create_app
from server.auth import COOKIE, save_user
from server.database import connection

PASSWORD = 'correct-warehouse-password'


@pytest.fixture
def setup(tmp_path):
    storage = tmp_path / 'data'
    app = create_app(storage, tmp_path / 'dist')
    save_user(storage, 'operator', PASSWORD)
    with TestClient(app) as client:
        yield client, storage, app


def login(client, username='operator', password=PASSWORD):
    return client.post('/api/auth/login', json={'username': username, 'password': password}, headers={'X-Warehouse-Request': 'true'})


def test_auth_required_for_records_mutations_and_photographs(setup):
    client, _, _ = setup
    for method, url in [('GET', '/api/assets'), ('GET', '/api/assets/1'), ('POST', '/api/assets'), ('PUT', '/api/assets/1'), ('DELETE', '/api/assets/1'), ('GET', '/uploads/photo.jpg')]:
        response = client.request(method, url)
        assert response.status_code == 401
        assert response.headers['cache-control'] == 'no-store'
    assert client.get('/api/health').status_code == 200
    assert client.get('/api/auth/me').status_code == 401


def test_login_cookie_and_session_storage(setup):
    client, storage, _ = setup
    response = login(client, 'OPERATOR')
    assert response.status_code == 200
    assert response.json()['username'] == 'operator'
    assert response.headers['cache-control'] == 'no-store'
    cookie = response.headers['set-cookie'].lower()
    assert 'httponly' in cookie and 'samesite=strict' in cookie
    assert 'max-age=43200' in cookie
    assert client.get('/api/auth/me').json() == response.json()
    assert client.get('/api/assets').status_code == 200
    with connection(storage) as db:
        user = db.execute('SELECT * FROM users').fetchone()
        session = db.execute('SELECT * FROM sessions').fetchone()
    assert PASSWORD not in user['password_hash']
    assert user['password_hash'].startswith('scrypt$')
    assert session['token_hash'] != client.cookies.get(COOKIE)


def test_csrf_and_logout_revokes_session(setup):
    client, _, app = setup
    auth = login(client).json()
    token = client.cookies.get(COOKIE)
    for method, url in [('POST', '/api/assets'), ('PUT', '/api/assets/1'), ('DELETE', '/api/assets/1'), ('POST', '/api/auth/logout')]:
        assert client.request(method, url).status_code == 403
        assert client.request(method, url, headers={'X-CSRF-Token': 'wrong'}).status_code == 403
    assert client.get('/api/assets').status_code == 200
    response = client.post('/api/auth/logout', headers={'X-CSRF-Token': auth['csrfToken']})
    assert response.status_code == 204
    assert COOKIE not in client.cookies
    with TestClient(app) as replay:
        replay.cookies.set(COOKIE, token)
        assert replay.get('/api/auth/me').status_code == 401
        assert replay.get('/api/assets').status_code == 401


def test_expiration_and_password_reset(setup):
    client, storage, _ = setup
    login(client)
    with connection(storage) as db:
        db.execute('UPDATE sessions SET expires_at = ?', [int(time.time()) - 1])
    assert client.get('/api/auth/me').status_code == 401
    assert client.get('/api/assets').status_code == 401
    login(client)
    save_user(storage, 'operator', 'new-warehouse-password')
    assert client.get('/api/auth/me').status_code == 401
    assert login(client).status_code == 401
    assert login(client, password='new-warehouse-password').status_code == 200


def test_login_rotates_and_session_survives_restart(setup, tmp_path):
    client, storage, _ = setup
    login(client)
    old = client.cookies.get(COOKIE)
    login(client)
    current = client.cookies.get(COOKIE)
    assert current != old
    with TestClient(create_app(storage, tmp_path / 'dist')) as restarted:
        restarted.cookies.set(COOKIE, current)
        assert restarted.get('/api/auth/me').status_code == 200
        restarted.cookies.set(COOKIE, old)
        assert restarted.get('/api/auth/me').status_code == 401


def test_invalid_login_rate_limit_and_window(setup):
    client, storage, _ = setup
    for username in ['operator', 'missing', 'operator', 'missing', 'operator']:
        response = login(client, username, 'incorrect')
        assert response.status_code == 401
        assert response.json()['error']['message'] == 'Incorrect username or password.'
        assert COOKIE not in client.cookies
    blocked = login(client)
    assert blocked.status_code == 429
    assert blocked.headers['retry-after'] == '900'
    with connection(storage) as db:
        db.execute('UPDATE login_attempts SET attempted_at = 0')
    assert login(client).status_code == 200


def test_login_requires_custom_header_and_secure_cookie(setup, monkeypatch):
    client, _, _ = setup
    assert client.post('/api/auth/login', json={'username': 'operator', 'password': PASSWORD}).status_code == 403
    monkeypatch.setenv('AUTH_COOKIE_SECURE', 'true')
    assert 'Secure' in login(client).headers['set-cookie']


def test_password_and_username_policy(setup):
    _, storage, _ = setup
    for username, password in [('operator', 'short'), ('invalid user', PASSWORD), ('', PASSWORD), ('operator', 'x' * 257)]:
        with pytest.raises(ValueError):
            save_user(storage, username, password)


def test_password_reset_during_login_cannot_issue_old_session(setup, monkeypatch):
    client, storage, _ = setup
    from server import auth
    verify = auth.verify_password

    def reset_during_verification(password, encoded):
        result = verify(password, encoded)
        save_user(storage, 'operator', 'replacement-password')
        return result

    monkeypatch.setattr(auth, 'verify_password', reset_during_verification)
    assert login(client).status_code == 401
    with connection(storage) as db:
        assert db.execute('SELECT COUNT(*) FROM sessions').fetchone()[0] == 0


def test_hosted_bootstrap_creates_account_and_preserves_it_on_restart(tmp_path, monkeypatch):
    storage = tmp_path / 'data'
    monkeypatch.setenv('AUTH_BOOTSTRAP_USERNAME', 'operator')
    monkeypatch.setenv('AUTH_BOOTSTRAP_PASSWORD', PASSWORD)
    with TestClient(create_app(storage, tmp_path / 'dist')) as client:
        assert login(client).status_code == 200
        session = client.cookies.get(COOKIE)
    monkeypatch.setenv('AUTH_BOOTSTRAP_PASSWORD', 'different-bootstrap-password')
    with TestClient(create_app(storage, tmp_path / 'dist')) as restarted:
        restarted.cookies.set(COOKIE, session)
        assert restarted.get('/api/auth/me').status_code == 200
        assert login(restarted).status_code == 200
        assert login(restarted, password='different-bootstrap-password').status_code == 401
    monkeypatch.delenv('AUTH_BOOTSTRAP_USERNAME')
    monkeypatch.delenv('AUTH_BOOTSTRAP_PASSWORD')
    with TestClient(create_app(storage, tmp_path / 'dist')) as without_bootstrap:
        assert login(without_bootstrap).status_code == 200


def test_hosted_bootstrap_requires_complete_valid_credentials(tmp_path, monkeypatch):
    monkeypatch.setenv('AUTH_BOOTSTRAP_USERNAME', 'operator')
    monkeypatch.delenv('AUTH_BOOTSTRAP_PASSWORD', raising=False)
    with pytest.raises(ValueError, match='Set both'):
        create_app(tmp_path / 'data')
    monkeypatch.setenv('AUTH_BOOTSTRAP_PASSWORD', 'short')
    with pytest.raises(ValueError, match='Password must be'):
        create_app(tmp_path / 'data')
