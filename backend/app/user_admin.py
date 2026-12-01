"""User management against Firebase Auth + Firestore (users/{uid}).

Same operations as backend/manage_users.py, exposed as functions for the admin console API.
All functions are synchronous (Admin SDK) - call them with asyncio.to_thread.
"""
from firebase_admin import auth as fb_auth
from firebase_admin import firestore

from . import auth, config

ROLES = ("pending", "analyst", "admin")


def _col():
    return firestore.client().collection(config.USERS_COLLECTION)


def _forget(uid: str) -> None:
    auth._role_cache.pop(uid, None)  # take effect immediately instead of after the 60 s role cache


def list_users() -> list[dict]:
    profiles = {d.id: (d.to_dict() or {}) for d in _col().stream()}
    out = []
    for u in fb_auth.list_users().iterate_all():
        p = profiles.get(u.uid, {})
        meta = u.user_metadata
        out.append({
            "uid": u.uid,
            "email": u.email or p.get("email", ""),
            "displayName": p.get("displayName") or u.display_name or "",
            "organization": p.get("organization", ""),
            "role": p.get("role", "pending"),
            "disabled": bool(u.disabled),
            "createdAt": meta.creation_timestamp if meta else None,
            "lastSignIn": meta.last_sign_in_timestamp if meta else None,
        })
    out.sort(key=lambda x: (x["role"] != "pending", x["email"].lower()))  # pending first
    return out


def create_user(email: str, password: str, name: str, organization: str, role: str) -> dict:
    u = fb_auth.create_user(email=email, password=password, display_name=name)
    _col().document(u.uid).set({
        "displayName": name, "email": email, "organization": organization, "role": role,
        "createdAt": firestore.SERVER_TIMESTAMP, "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    return {"uid": u.uid, "email": email, "role": role}


def set_role(uid: str, role: str) -> None:
    u = fb_auth.get_user(uid)  # 404-style error if it does not exist
    _col().document(uid).set(
        {"role": role, "email": u.email or "", "updatedAt": firestore.SERVER_TIMESTAMP}, merge=True)
    _forget(uid)


def set_password(uid: str, password: str) -> None:
    fb_auth.update_user(uid, password=password)


def set_disabled(uid: str, disabled: bool) -> None:
    fb_auth.update_user(uid, disabled=disabled)
    _forget(uid)


def delete_user(uid: str) -> None:
    fb_auth.delete_user(uid)
    _col().document(uid).delete()
    _forget(uid)
