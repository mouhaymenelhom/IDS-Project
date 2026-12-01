"""Authentication for the secret admin console (separate from Firebase user login).

The console signs in with a username/password from .env (ADMIN_USERNAME / ADMIN_PASSWORD, default admin/admin)
and receives a short-lived HMAC-signed bearer token. Failed logins are rate-limited per client IP.
"""
import base64
import hashlib
import hmac
import json
import logging
import secrets
import time

from fastapi import Depends, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from . import config

log = logging.getLogger("nids.admin")
_bearer = HTTPBearer(auto_error=False)
_SECRET = (config.ADMIN_TOKEN_SECRET or secrets.token_hex(32)).encode()

MAX_FAILS = 5
FAIL_WINDOW_SECONDS = 300
_fails: dict[str, list[float]] = {}


def warn_if_default_credentials() -> None:
    if config.ADMIN_USERNAME == "admin" and config.ADMIN_PASSWORD == "admin":
        log.warning("Admin console is using the DEFAULT admin/admin credentials - set ADMIN_USERNAME and "
                    "ADMIN_PASSWORD in .env before exposing this server to anyone else.")


def _b64(b: bytes) -> str:
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def _unb64(s: str) -> bytes:
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def _sign(payload: str) -> str:
    return _b64(hmac.new(_SECRET, payload.encode(), hashlib.sha256).digest())


def _client_ip(req: Request) -> str:
    return req.client.host if req.client else "unknown"


def _check_rate(ip: str) -> None:
    now = time.monotonic()
    recent = [t for t in _fails.get(ip, []) if now - t < FAIL_WINDOW_SECONDS]
    _fails[ip] = recent
    if len(recent) >= MAX_FAILS:
        raise HTTPException(429, "Too many failed attempts. Try again in a few minutes.")


def login(req: Request, username: str, password: str) -> dict:
    ip = _client_ip(req)
    _check_rate(ip)
    # Compare both fields in constant time and without short-circuiting.
    ok_user = hmac.compare_digest(username.encode(), config.ADMIN_USERNAME.encode())
    ok_pass = hmac.compare_digest(password.encode(), config.ADMIN_PASSWORD.encode())
    if not (ok_user and ok_pass):
        _fails.setdefault(ip, []).append(time.monotonic())
        log.warning("Failed admin console login from %s", ip)
        raise HTTPException(401, "Invalid admin username or password")
    _fails.pop(ip, None)
    exp = int(time.time()) + config.ADMIN_TOKEN_TTL_SECONDS
    payload = _b64(json.dumps({"sub": "admin-console", "exp": exp}).encode())
    return {"token": f"{payload}.{_sign(payload)}", "expires_at": exp}


def _verify(token: str) -> bool:
    try:
        payload, sig = token.split(".", 1)
        if not hmac.compare_digest(sig, _sign(payload)):
            return False
        data = json.loads(_unb64(payload))
        return data.get("sub") == "admin-console" and int(data["exp"]) > time.time()
    except Exception:
        return False


async def require_admin(creds: HTTPAuthorizationCredentials | None = Depends(_bearer)) -> None:
    if not creds or not _verify(creds.credentials):
        raise HTTPException(401, "Admin session missing or expired")
