"""Admin CLI for NIDS users (Firebase Auth + Firestore profile in users/{uid}).

  python manage_users.py create  you@example.com "Your Name" --role admin   (asks for a password)
  python manage_users.py list
  python manage_users.py set-role you@example.com analyst      (approve a pending sign-up)
  python manage_users.py set-role you@example.com pending      (revoke access)
  python manage_users.py delete  you@example.com               (removes the account AND the profile)

Uses the same service account as the API (FIREBASE_CREDENTIALS in .env). Roles: pending, analyst, admin.
The API caches roles for up to 60 s, so a change takes effect within a minute.
"""
import argparse
import getpass
import sys

from firebase_admin import auth as fb_auth
from firebase_admin import firestore

from app import config
from app.auth import init_firebase

ROLES = ("pending", "analyst", "admin")


def _db():
    return firestore.client()


def _uid(email: str) -> str:
    return fb_auth.get_user_by_email(email).uid


def cmd_create(a):
    pw = a.password or getpass.getpass("Password (min 6 chars): ")
    u = fb_auth.create_user(email=a.email, password=pw, display_name=a.name)
    _db().collection(config.USERS_COLLECTION).document(u.uid).set({
        "displayName": a.name, "email": a.email, "organization": a.organization or "",
        "role": a.role, "createdAt": firestore.SERVER_TIMESTAMP, "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    print(f"Created {a.email} (uid {u.uid}) with role {a.role}")


def cmd_set_role(a):
    uid = _uid(a.email)
    _db().collection(config.USERS_COLLECTION).document(uid).set(
        {"role": a.role, "updatedAt": firestore.SERVER_TIMESTAMP}, merge=True)
    print(f"{a.email} -> {a.role}")


def cmd_list(_):
    for d in _db().collection(config.USERS_COLLECTION).stream():
        x = d.to_dict() or {}
        print(f"{x.get('role', '?'):8} {x.get('email', '?'):32} {x.get('displayName', '')}  [{d.id}]")


def cmd_delete(a):
    uid = _uid(a.email)
    fb_auth.delete_user(uid)
    _db().collection(config.USERS_COLLECTION).document(uid).delete()
    print(f"Deleted {a.email}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("create"); c.add_argument("email"); c.add_argument("name")
    c.add_argument("--role", choices=ROLES, default="analyst"); c.add_argument("--password")
    c.add_argument("--organization"); c.set_defaults(fn=cmd_create)
    s = sub.add_parser("set-role"); s.add_argument("email"); s.add_argument("role", choices=ROLES)
    s.set_defaults(fn=cmd_set_role)
    sub.add_parser("list").set_defaults(fn=cmd_list)
    d = sub.add_parser("delete"); d.add_argument("email"); d.set_defaults(fn=cmd_delete)
    a = ap.parse_args()
    if not init_firebase():
        sys.exit("Firebase not configured: set FIREBASE_CREDENTIALS in .env (service-account JSON).")
    a.fn(a)


if __name__ == "__main__":
    main()
