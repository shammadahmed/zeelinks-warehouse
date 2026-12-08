"""Password hashing, revocable sessions, and login endpoints."""
import hashlib
import hmac
import os
import re
import secrets
import time
from pathlib import Path
from typing import Annotated

from fastapi import APIRouter, Header, Request, Response
from pydantic import BaseModel, Field

from .database import connection
from .errors import AppError

COOKIE = 'warehouse_session'
SESSION_SECONDS = 12 * 60 * 60
LOGIN_WINDOW = 15 * 60


def hash_password(password: str) -> str:
    salt = secrets.token_hex(16)
    digest = hashlib.scrypt(password.encode(), salt=bytes.fromhex(salt), n=16384, r=8, p=1).hex()
    return f'scrypt${salt}${digest}'


def verify_password(password: str, encoded: str) -> bool:
    _, salt, expected = encoded.split('$')
    actual = hashlib.scrypt(password.encode(), salt=bytes.fromhex(salt), n=16384, r=8, p=1).hex()
    return hmac.compare_digest(actual, expected)


def save_user(storage: Path, username: str, password: str, *, create_only: bool = False):
    username = username.strip()
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.-]{0,49}', username):
        raise ValueError('Username must be 1–50 letters, numbers, dots, dashes, or underscores.')
    if not 12 <= len(password) <= 256:
        raise ValueError('Password must be between 12 and 256 characters.')
    encoded = hash_password(password)
    with connection(storage) as db:
        db.execute('BEGIN IMMEDIATE')
        if create_only:
            db.execute('INSERT INTO users VALUES (?, ?) ON CONFLICT(username) DO NOTHING', [username, encoded])
        else:
            db.execute('INSERT INTO users VALUES (?, ?) ON CONFLICT(username) DO UPDATE SET password_hash = excluded.password_hash', [username, encoded])
            db.execute('DELETE FROM sessions WHERE username = ? COLLATE NOCASE', [username])


def bootstrap_user(storage: Path):
    """Provision a hosted account without replacing passwords on redeployment."""
    username = os.environ.get('AUTH_BOOTSTRAP_USERNAME')
    password = os.environ.get('AUTH_BOOTSTRAP_PASSWORD')
    if username is None and password is None:
        return
    if not username or not password:
        raise ValueError('Set both AUTH_BOOTSTRAP_USERNAME and AUTH_BOOTSTRAP_PASSWORD, or remove both.')
    with connection(storage) as db:
        exists = db.execute('SELECT 1 FROM users WHERE username = ? COLLATE NOCASE', [username.strip()]).fetchone()
    if not exists:
        save_user(storage, username, password, create_only=True)


def token_hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def require_session(storage: Path, request: Request):
    token = request.cookies.get(COOKIE, '')
    if not token or len(token) > 128:
        raise AppError(401, 'AUTH_REQUIRED', 'Please sign in to continue.')
    with connection(storage) as db:
        session = db.execute('SELECT * FROM sessions WHERE token_hash = ? AND expires_at > ?', [token_hash(token), int(time.time())]).fetchone()
    if session is None:
        raise AppError(401, 'SESSION_EXPIRED', 'Your session has expired. Please sign in again.')
    if request.method not in {'GET', 'HEAD', 'OPTIONS'}:
        supplied = request.headers.get('X-CSRF-Token', '')
        if not hmac.compare_digest(supplied.encode(), session['csrf_token'].encode()):
            raise AppError(403, 'INVALID_CSRF_TOKEN', 'Invalid request token. Refresh the page and try again.')
    return session


class Credentials(BaseModel):
    username: str = Field(min_length=1, max_length=50)
    password: str = Field(min_length=1, max_length=256)


def auth_router(storage: Path):
    router = APIRouter(prefix='/api/auth', tags=['Authentication'])
    # Unknown usernames still perform the same expensive password verification.
    dummy_hash = hash_password(secrets.token_urlsafe(32))

    @router.post('/login')
    def login(credentials: Credentials, request: Request, response: Response,
              warehouse_request: Annotated[str | None, Header(alias='X-Warehouse-Request')] = None):
        # A custom header prevents cross-site form submissions from logging a
        # victim into an attacker's account. Cross-origin CORS is not enabled.
        if warehouse_request != 'true':
            raise AppError(403, 'INVALID_LOGIN_REQUEST', 'Invalid login request.')
        now = int(time.time())
        client = request.client.host if request.client else 'unknown'
        with connection(storage) as db:
            db.execute('BEGIN IMMEDIATE')
            db.execute('DELETE FROM login_attempts WHERE attempted_at <= ?', [now - LOGIN_WINDOW])
            count = db.execute('SELECT COUNT(*) FROM login_attempts WHERE client = ?', [client]).fetchone()[0]
            if count >= 5:
                raise AppError(429, 'LOGIN_RATE_LIMITED', 'Too many login attempts. Try again in 15 minutes.', headers={'Retry-After': str(LOGIN_WINDOW)})
            # Count before checking the password so parallel attempts cannot
            # bypass the limit. Successful logins remove their own attempt.
            attempt = db.execute('INSERT INTO login_attempts VALUES (?, ?)', [client, now]).lastrowid
            user = db.execute('SELECT * FROM users WHERE username = ? COLLATE NOCASE', [credentials.username.strip()]).fetchone()
        valid = verify_password(credentials.password, user['password_hash'] if user else dummy_hash)
        if not valid or user is None:
            raise AppError(401, 'INVALID_CREDENTIALS', 'Incorrect username or password.')
        token, csrf = secrets.token_urlsafe(32), secrets.token_urlsafe(32)
        with connection(storage) as db:
            db.execute('BEGIN IMMEDIATE')
            current = db.execute('SELECT password_hash FROM users WHERE username = ?', [user['username']]).fetchone()
            if current is None or current['password_hash'] != user['password_hash']:
                raise AppError(401, 'CREDENTIALS_CHANGED', 'Account credentials changed. Please sign in again.')
            db.execute('DELETE FROM login_attempts WHERE rowid = ?', [attempt])
            db.execute('DELETE FROM sessions WHERE expires_at <= ?', [now])
            # A fresh login rotates the current browser session.
            db.execute('DELETE FROM sessions WHERE token_hash = ?', [token_hash(request.cookies.get(COOKIE, ''))])
            db.execute('INSERT INTO sessions VALUES (?, ?, ?, ?)', [token_hash(token), user['username'], csrf, now + SESSION_SECONDS])
        response.set_cookie(COOKIE, token, max_age=SESSION_SECONDS, httponly=True,
                            secure=os.environ.get('AUTH_COOKIE_SECURE', '').lower() == 'true', samesite='strict', path='/')
        return {'username': user['username'], 'csrfToken': csrf}

    @router.get('/me')
    def me(request: Request):
        session = require_session(storage, request)
        return {'username': session['username'], 'csrfToken': session['csrf_token']}

    @router.post('/logout', status_code=204)
    def logout(request: Request):
        session = require_session(storage, request)
        with connection(storage) as db:
            db.execute('DELETE FROM sessions WHERE token_hash = ?', [session['token_hash']])
        response = Response(status_code=204)
        response.delete_cookie(COOKIE, path='/', samesite='strict')
        return response

    return router
