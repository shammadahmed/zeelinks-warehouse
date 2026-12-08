import logging

import pytest
from fastapi.testclient import TestClient

from server.app import create_app
from server.auth import save_user
from server.errors import AppError


@pytest.fixture
def client(tmp_path):
    storage = tmp_path / 'data'
    app = create_app(storage, tmp_path / 'dist')
    save_user(storage, 'operator', 'warehouse-test-password')

    @app.get('/test-unexpected')
    def unexpected():
        raise RuntimeError('private-database-diagnostic')

    @app.get('/test-known-failure')
    def known_failure():
        raise AppError(500, 'ASSET_SAVE_FAILED', 'Could not save the asset. Please try again.')

    with TestClient(app) as client:
        auth = client.post('/api/auth/login', json={'username': 'operator', 'password': 'warehouse-test-password'}, headers={'X-Warehouse-Request': 'true'})
        client.headers['X-CSRF-Token'] = auth.json()['csrfToken']
        yield client


def envelope(response, code, fields=None):
    error = response.json()['error']
    assert set(error) == {'code', 'message', 'fields', 'requestId'}
    assert error['code'] == code
    assert error['requestId'] == response.headers['x-request-id']
    assert len(error['requestId']) == 32
    assert response.headers['cache-control'] == 'no-store'
    if fields is not None:
        assert error['fields'] == fields
    return error


def test_validation_errors_have_safe_field_messages(client):
    response = client.put('/api/assets/1', data={'assetId': 'x' * 81})
    assert response.status_code == 422
    error = envelope(response, 'VALIDATION_ERROR')
    assert error['fields'] == {'assetId': 'Use at most 80 characters.', 'category': 'This field is required.'}
    assert 'x' * 81 not in response.text
    response = client.get('/api/assets?limit=0')
    assert response.status_code == 422
    assert envelope(response, 'VALIDATION_ERROR')['fields'] == {'limit': 'Enter a valid value.'}


def test_json_errors_never_echo_password(client, caplog):
    response = client.post('/api/auth/login', content=b'{"password":"secret-value",', headers={'Content-Type': 'application/json', 'X-Warehouse-Request': 'true'})
    assert response.status_code == 422
    envelope(response, 'INVALID_JSON', {})
    assert 'secret-value' not in response.text
    assert 'secret-value' not in caplog.text


def test_expected_errors_and_http_fallbacks(client):
    for url, code in [('/api/assets/9999', 'ASSET_NOT_FOUND'), ('/api/missing', 'ENDPOINT_NOT_FOUND'), ('/uploads/missing.jpg', 'NOT_FOUND')]:
        response = client.get(url)
        assert response.status_code == 404
        envelope(response, code, {})
    response = client.post('/test-known-failure')
    assert response.status_code == 405
    envelope(response, 'METHOD_NOT_ALLOWED', {})
    assert 'GET' in response.headers['allow']
    response = client.post('/api/assets', data={'assetId': 'A', 'category': 'Tools'}, files={'photo': ('x.jpg', b'bad image', 'image/jpeg')})
    assert response.status_code == 400
    assert 'photo' in envelope(response, 'INVALID_PHOTO')['fields']


def test_duplicate_id_has_field_error_and_preserves_record(client):
    import io
    from PIL import Image
    def photograph():
        output = io.BytesIO()
        Image.new('RGB', (20, 20)).save(output, 'PNG')
        return output.getvalue()
    def create():
        return client.post('/api/assets', data={'assetId': 'WH-001', 'category': 'Tools'}, files={'photo': ('x.png', photograph(), 'image/png')})
    assert create().status_code == 201
    response = create()
    assert response.status_code == 409
    envelope(response, 'ASSET_ID_EXISTS', {'assetId': 'Choose a unique Asset ID.'})
    assert client.get('/api/assets').json()['total'] == 1


def test_unexpected_error_has_generic_message_and_correlated_traceback(client, caplog):
    with caplog.at_level(logging.ERROR, logger='warehouse.errors'):
        response = client.get('/test-unexpected')
    assert response.status_code == 500
    error = envelope(response, 'INTERNAL_ERROR', {})
    assert 'private-database-diagnostic' not in response.text
    assert 'RuntimeError' not in response.text
    assert 'private-database-diagnostic' in caplog.text
    assert error['requestId'] in caplog.text
    assert any(record.exc_info for record in caplog.records)
    assert response.headers['x-content-type-options'] == 'nosniff'


def test_expected_failure_and_request_ids(client):
    response = client.get('/test-known-failure')
    assert response.status_code == 500
    assert envelope(response, 'ASSET_SAVE_FAILED')['message'] == 'Could not save the asset. Please try again.'
    first = client.get('/api/health', headers={'X-Request-ID': 'untrusted-id'})
    second = client.get('/api/health')
    assert first.headers['x-request-id'] != 'untrusted-id'
    assert first.headers['x-request-id'] != second.headers['x-request-id']


def test_auth_middleware_and_rate_limit_use_same_envelope(client):
    response = client.delete('/api/assets/1', headers={'X-CSRF-Token': 'wrong'})
    assert response.status_code == 403
    envelope(response, 'INVALID_CSRF_TOKEN')
    client.cookies.clear()
    assert envelope(client.get('/api/assets'), 'AUTH_REQUIRED')
    for _ in range(5):
        response = client.post('/api/auth/login', json={'username': 'operator', 'password': 'wrong'}, headers={'X-Warehouse-Request': 'true'})
        assert response.status_code == 401
        envelope(response, 'INVALID_CREDENTIALS')
    response = client.post('/api/auth/login', json={'username': 'operator', 'password': 'wrong'}, headers={'X-Warehouse-Request': 'true'})
    assert response.status_code == 429
    envelope(response, 'LOGIN_RATE_LIMITED')
    assert response.headers['retry-after'] == '900'


def test_openapi_documents_envelope(client):
    schema = client.get('/openapi.json').json()
    assert 'ErrorEnvelope' in schema['components']['schemas']
    for status in ['401', '422', '500']:
        response = schema['paths']['/api/assets']['get']['responses'][status]
        assert response['content']['application/json']['schema']['$ref'] == '#/components/schemas/ErrorEnvelope'
