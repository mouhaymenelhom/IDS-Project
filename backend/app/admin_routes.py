"""REST API behind the secret admin console: sign in as admin, then list / create / approve / delete users."""
import asyncio
import logging
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Request
from firebase_admin import auth as fb_auth
from pydantic import BaseModel, Field

from . import admin_auth, user_admin
from .auth import auth_configured

log = logging.getLogger("nids.admin")
router = APIRouter(prefix="/api/v1/admin")
protected = APIRouter(prefix="/api/v1/admin", dependencies=[Depends(admin_auth.require_admin)])

Role = Literal["pending", "analyst", "admin"]


class AdminLogin(BaseModel):
    username: str = Field(max_length=200)
    password: str = Field(max_length=200)


class NewUser(BaseModel):
    email: str = Field(pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$", max_length=200)
    password: str = Field(min_length=6, max_length=200)
    name: str = Field(min_length=1, max_length=80)
    organization: str = Field(default="", max_length=80)
    role: Role = "analyst"


class RoleBody(BaseModel):
    role: Role


class PasswordBody(BaseModel):
    password: str = Field(min_length=6, max_length=200)


class DisabledBody(BaseModel):
    disabled: bool


async def _run(fn, *args):
    if not auth_configured():
        raise HTTPException(503, "Firebase is not configured on the server (set FIREBASE_CREDENTIALS in .env)")
    try:
        return await asyncio.to_thread(fn, *args)
    except fb_auth.EmailAlreadyExistsError:
        raise HTTPException(409, "An account with this email already exists")
    except fb_auth.UserNotFoundError:
        raise HTTPException(404, "User not found")
    except ValueError as e:  # invalid email / weak password rejected by the SDK
        raise HTTPException(422, str(e))
    except HTTPException:
        raise
    except Exception as e:
        log.error("Admin operation %s failed: %s", getattr(fn, "__name__", fn), e)
        raise HTTPException(503, "Firebase request failed - check the backend log")


@router.post("/login")
async def admin_login(req: Request, body: AdminLogin):
    return admin_auth.login(req, body.username, body.password)


@protected.get("/users")
async def list_users():
    return {"users": await _run(user_admin.list_users)}


@protected.post("/users", status_code=201)
async def create_user(body: NewUser):
    return await _run(user_admin.create_user, body.email.strip(), body.password, body.name.strip(),
                      body.organization.strip(), body.role)


@protected.patch("/users/{uid}/role")
async def set_role(uid: str, body: RoleBody):
    await _run(user_admin.set_role, uid, body.role)
    return {"uid": uid, "role": body.role}


@protected.patch("/users/{uid}/password")
async def set_password(uid: str, body: PasswordBody):
    await _run(user_admin.set_password, uid, body.password)
    return {"uid": uid}


@protected.patch("/users/{uid}/disabled")
async def set_disabled(uid: str, body: DisabledBody):
    await _run(user_admin.set_disabled, uid, body.disabled)
    return {"uid": uid, "disabled": body.disabled}


@protected.delete("/users/{uid}")
async def delete_user(uid: str):
    await _run(user_admin.delete_user, uid)
    return {"uid": uid, "deleted": True}
