"""Firebase authentication.

The Flutter app signs users in with Firebase Auth and sends the Firebase ID token as a Bearer token.
The backend verifies it with the Firebase Admin SDK (signature, expiry, audience) and then reads the
user's role from Firestore (users/{uid}.role). Only roles listed in ALLOWED_ROLES may use the API;
new sign-ups get the role "pending" until an admin approves them (see backend/manage_users.py).
"""
import asyncio
import logging
import os
import time
from dataclasses import dataclass

import firebase_admin
from fastapi import Depends, HTTPException, WebSocket
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from firebase_admin import auth as fb_auth
from firebase_admin import credentials, firestore

from . import config

log = logging.getLogger("nids.auth")
_bearer = HTTPBearer(auto_error=False)

_app: firebase_admin.App | None = None
_db = None
_role_cache: dict[str, tuple[float, str]] = {}  # uid -> (expires_at, role)
ROLE_TTL_SECONDS = 60.0


@dataclass(frozen=True)
class AuthUser:
    uid: str
    email: str | None
    role: str


def init_firebase() -> bool:
    """Initialise the Admin SDK once. Returns False (and logs why) if credentials are missing."""
    global _app, _db
    if _app is not None:
        return True
    try:
        if config.FIREBASE_CREDENTIALS and config.FIREBASE_CREDENTIALS.exists():
            cred = credentials.Certificate(str(config.FIREBASE_CREDENTIALS))
        elif os.getenv("GOOGLE_APPLICATION_CREDENTIALS"):
            cred = credentials.ApplicationDefault()
        else:
            log.warning("No Firebase credentials found (FIREBASE_CREDENTIALS=%s)", config.FIREBASE_CREDENTIALS)
            return False
        options = {"projectId": config.FIREBASE_PROJECT_ID} if config.FIREBASE_PROJECT_ID else None
        _app = firebase_admin.initialize_app(cred, options)
        _db = firestore.client(_app)
        return True
    except Exception as e:  # bad JSON, wrong project, ...
        log.error("Firebase Admin SDK init failed: %s", e)
        _app = None
        return False


def auth_configured() -> bool:
    return _app is not None


def _fetch_role(uid: str) -> str:
    doc = _db.collection(config.USERS_COLLECTION).document(uid).get()
    if not doc.exists:
        return "pending"
    return str((doc.to_dict() or {}).get("role", "pending"))


def _authenticate_sync(token: str) -> AuthUser:
    try:
        decoded = fb_auth.verify_id_token(token, app=_app)
    except Exception:
        raise HTTPException(401, "Invalid or expired Firebase token")
    uid = decoded["uid"]
    now = time.monotonic()
    hit = _role_cache.get(uid)
    if hit and hit[0] > now:
        role = hit[1]
    else:
        try:
            role = _fetch_role(uid)
        except Exception as e:
            log.error("Firestore role lookup failed: %s", e)
            raise HTTPException(503, "User directory (Firestore) unavailable")
        _role_cache[uid] = (now + ROLE_TTL_SECONDS, role)
    if role not in config.ALLOWED_ROLES:
        raise HTTPException(403, "Your account is awaiting approval by an administrator")
    return AuthUser(uid=uid, email=decoded.get("email"), role=role)


async def authenticate(token: str) -> AuthUser:
    if not auth_configured():
        raise HTTPException(503, "Server auth is not configured (set FIREBASE_CREDENTIALS in .env)")
    # The Admin SDK is synchronous (certificate fetch + Firestore read), so keep it off the event loop.
    return await asyncio.to_thread(_authenticate_sync, token)


async def require_user(creds: HTTPAuthorizationCredentials | None = Depends(_bearer)) -> AuthUser:
    if not creds:
        raise HTTPException(401, "Invalid or missing token")
    return await authenticate(creds.credentials)


async def ws_user(ws: WebSocket) -> AuthUser | None:
    token = ws.query_params.get("token")
    if not token:
        return None
    try:
        return await authenticate(token)
    except HTTPException:
        return None
