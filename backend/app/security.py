"""
Password hashing, JWT tokens and the auth dependencies used by routers.
"""

from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

import bcrypt
import jwt
from fastapi import Depends, HTTPException, Query, Request, status

from app.config import settings
from database import get_db, row_to_dict


@dataclass
class CurrentUser:
    id: int
    role: str  # student | teacher | admin
    email: str
    name: str


def hash_password(password: str) -> str:
    return bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt(12)).decode("utf-8")


def verify_password(password: str, password_hash: str) -> bool:
    try:
        return bcrypt.checkpw(password.encode("utf-8"), password_hash.encode("utf-8"))
    except ValueError:  # malformed / placeholder hash
        return False


def create_token(user_id: int, role: str) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "role": role,
        "iat": now,
        "exp": now + timedelta(hours=settings.jwt_expiry_hours),
    }
    return jwt.encode(payload, settings.jwt_secret, algorithm=settings.jwt_algorithm)


def _decode(token: str) -> dict:
    try:
        return jwt.decode(token, settings.jwt_secret, algorithms=[settings.jwt_algorithm])
    except jwt.ExpiredSignatureError:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Your session has expired. Please sign in again.")
    except jwt.InvalidTokenError:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Invalid session. Please sign in again.")


def load_user(db, user_id: int) -> CurrentUser:
    cur = db.cursor()
    cur.execute(
        """
        SELECT u.user_id, u.role, u.email, u.status,
               COALESCE(s.sname, t.tname, a.aname, u.email) AS name
        FROM users u
        LEFT JOIN students s ON s.student_id = u.user_id
        LEFT JOIN teachers t ON t.teacher_id = u.user_id
        LEFT JOIN admins   a ON a.admin_id   = u.user_id
        WHERE u.user_id = ?
        """,
        (user_id,),
    )
    row = row_to_dict(cur)
    if not row or row["status"] != "active":
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Account not found or suspended.")
    return CurrentUser(id=row["user_id"], role=row["role"], email=row["email"], name=row["name"])


def _bearer(request: Request) -> str | None:
    header = request.headers.get("Authorization", "")
    return header[7:] if header.lower().startswith("bearer ") else None


def current_user(request: Request, db=Depends(get_db)) -> CurrentUser:
    token = _bearer(request)
    if not token:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Please sign in.")
    claims = _decode(token)
    return load_user(db, int(claims["sub"]))


def current_user_or_query_token(
    request: Request, token: str | None = Query(default=None), db=Depends(get_db)
) -> CurrentUser:
    """For file URLs opened directly by the browser (<img>, <iframe>, new tab),
    which can't send an Authorization header: accept ?token= as well."""
    raw = _bearer(request) or token
    if not raw:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Please sign in.")
    return load_user(db, int(_decode(raw)["sub"]))


def require_student(user: CurrentUser = Depends(current_user)) -> CurrentUser:
    if user.role != "student":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "This area is for students.")
    return user


def require_teacher(user: CurrentUser = Depends(current_user)) -> CurrentUser:
    if user.role != "teacher":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "This area is for teachers.")
    return user


def require_admin(user: CurrentUser = Depends(current_user)) -> CurrentUser:
    if user.role.lower() != "admin":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "This area is for administrators.")
    return user