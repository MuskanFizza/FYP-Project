from datetime import datetime, timedelta
import secrets
from fastapi import APIRouter, Depends, HTTPException
from passlib.context import CryptContext
from pydantic import BaseModel
from app.security import create_token
from database import get_db, row_to_dict, rows_to_dicts



router = APIRouter(tags=["Auth, Profiles & Notifications"])
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")


class LoginRequest(BaseModel):
    email: str
    password: str  # Simple plain-text password typed by user


class UpdateProfileRequest(BaseModel):
    full_name: str
    email: str


def _attach_role_profile(cur, user: dict) -> dict:
    user_id = user["user_id"]
    role = str(user["role"]).lower()

    if role == "student":
        cur.execute(
            """
            SELECT s.sname AS full_name, s.roll_number, s.semester_no, s.section_name, d.dept_name
            FROM students s
            LEFT JOIN departments d ON d.dept_id = s.dept_id
            WHERE s.student_id = ?
            """,
            (user_id,),
        )
    elif role == "teacher":
        cur.execute(
            """
            SELECT t.tname AS full_name, t.employee_id, d.dept_name
            FROM teachers t
            LEFT JOIN departments d ON d.dept_id = t.dept_id
            WHERE t.teacher_id = ?
            """,
            (user_id,),
        )
    else:
        cur.execute(
            """
            SELECT aname AS full_name, access_level
            FROM admins
            WHERE admin_id = ?
            """,
            (user_id,),
        )

    profile = row_to_dict(cur) or {}
    return {**user, **profile}


@router.post("/auth/login")
def login(payload: LoginRequest, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT user_id, email, password_hash, role, status
        FROM users
        WHERE LOWER(email) = LOWER(?)
        """,
        (payload.email.strip(),),
    )
    user = row_to_dict(cur)

    if not user or not pwd_context.verify(payload.password, user["password_hash"]):
        raise HTTPException(status_code=401, detail="Invalid email or password")

    if str(user.get("status", "active")).lower() != "active":
        raise HTTPException(status_code=403, detail="Account is suspended")

    # Never send password_hash back to the client
    user.pop("password_hash", None)
    merged_profile = _attach_role_profile(cur, user)
    access_token = create_token(int(user["user_id"]), str(user["role"]).lower())

    return {
        "message": "Login successful",
        "access_token": access_token,
        "token_type": "bearer",
        "user": merged_profile,
    }






# Add these models and routes inside your existing backend/routers/auth.py

class ForgotPasswordRequest(BaseModel):
    identifier: str  # Accepts either ARID number ('2025-ARID-5302') or email ('2025-arid-5302@biit.edu.pk')


class ResetPasswordRequest(BaseModel):
    email: str
    otp: str
    new_password: str


def _resolve_email(identifier: str) -> str:
    clean = identifier.strip().lower()
    if "@" in clean:
        return clean
    return f"{clean}@biit.edu.pk"


@router.post("/auth/forgot-password")
def forgot_password(payload: ForgotPasswordRequest, db=Depends(get_db)):
    email = _resolve_email(payload.identifier)
    cur = db.cursor()
    cur.execute(
        "SELECT user_id, email, status FROM users WHERE LOWER(email) = LOWER(?)",
        (email,),
    )
    user = row_to_dict(cur)
    if not user:
        raise HTTPException(status_code=404, detail="No account found for this ARID number or email")

    if str(user.get("status", "active")).lower() != "active":
        raise HTTPException(status_code=403, detail="Account is suspended")

    # Generate secure 6-digit OTP and hash it before storing
    otp_plain = f"{secrets.randbelow(1000000):06d}"
    otp_hashed = pwd_context.hash(otp_plain)
    expires_at = datetime.utcnow() + timedelta(minutes=15)

    # Invalidate any previous unused OTPs for this user
    cur.execute(
        "UPDATE password_resets SET is_used = 1 WHERE user_id = ? AND is_used = 0",
        (user["user_id"],),
    )
    cur.execute(
        """
        INSERT INTO password_resets (user_id, otp_hash, expires_at, is_used)
        VALUES (?, ?, ?, 0)
        """,
        (user["user_id"], otp_hashed, expires_at),
    )
    db.commit()

    # Mask email for UI display (e.g., 2025-••••@biit.edu.pk)
    local, domain = user["email"].split("@", 1)
    masked = f"{local[:4]}-••••@{domain}" if len(local) >= 4 else f"••••@{domain}"

    return {
        "message": "Verification code generated",
        "email": user["email"],
        "masked_email": masked,
        "expires_in_minutes": 15,
        # Returned for local FYP testing when SMTP is not configured; remove in production
        "dev_otp": otp_plain,
    }


@router.post("/auth/reset-password")
def reset_password(payload: ResetPasswordRequest, db=Depends(get_db)):
    if len(payload.new_password) < 8:
        raise HTTPException(status_code=400, detail="Password must be at least 8 characters")

    cur = db.cursor()
    cur.execute(
        "SELECT user_id FROM users WHERE LOWER(email) = LOWER(?)",
        (payload.email.strip(),),
    )
    user = row_to_dict(cur)
    if not user:
        raise HTTPException(status_code=404, detail="University email not found")

    # Fetch latest unused reset token
    cur.execute(
        """
        SELECT TOP 1 reset_id, otp_hash, expires_at
        FROM password_resets
        WHERE user_id = ? AND is_used = 0
        ORDER BY reset_id DESC
        """,
        (user["user_id"],),
    )
    reset_row = row_to_dict(cur)

    if not reset_row:
        raise HTTPException(status_code=400, detail="No active reset request. Please request a new code.")

    if datetime.utcnow() > reset_row["expires_at"]:
        raise HTTPException(status_code=400, detail="Verification code expired. Please request a new one.")

    if not pwd_context.verify(payload.otp.strip(), reset_row["otp_hash"]):
        raise HTTPException(status_code=400, detail="Invalid 6-digit verification code")

    # Hash the new plain-text password with bcrypt and mark OTP as used
    new_password_hash = pwd_context.hash(payload.new_password)
    cur.execute(
        "UPDATE users SET password_hash = ? WHERE user_id = ?",
        (new_password_hash, user["user_id"]),
    )
    cur.execute(
        "UPDATE password_resets SET is_used = 1 WHERE reset_id = ?",
        (reset_row["reset_id"],),
    )
    db.commit()

    return {"message": "Password updated and hashed successfully"}




# @router.post("/auth/reset-password")
# def reset_password(payload: ResetPasswordRequest, db=Depends(get_db)):
#     cur = db.cursor()
#     cur.execute(
#         "SELECT user_id FROM users WHERE LOWER(email) = LOWER(?)",
#         (payload.email.strip(),),
#     )
#     user = row_to_dict(cur)
#     if not user:
#         raise HTTPException(status_code=404, detail="University email not found")

#     new_hash = pwd_context.hash(payload.new_password)
#     cur.execute(
#         "UPDATE users SET password_hash = ? WHERE user_id = ?",
#         (new_hash, user["user_id"]),
#     )
#     db.commit()
#     return {"message": "Password updated and hashed successfully"}


@router.get("/users/{user_id}")
def get_user_profile(user_id: int, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        "SELECT user_id, email, role, status FROM users WHERE user_id = ?",
        (user_id,),
    )
    user = row_to_dict(cur)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")

    return {"user": _attach_role_profile(cur, user)}


@router.patch("/users/{user_id}/profile")
def update_user_profile(user_id: int, payload: UpdateProfileRequest, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute("SELECT role FROM users WHERE user_id = ?", (user_id,))
    user = row_to_dict(cur)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")

    cur.execute(
        "UPDATE users SET email = ? WHERE user_id = ?",
        (payload.email.strip(), user_id),
    )
    role = str(user["role"]).lower()
    if role == "student":
        cur.execute(
            "UPDATE students SET sname = ? WHERE student_id = ?",
            (payload.full_name.strip(), user_id),
        )
    elif role == "teacher":
        cur.execute(
            "UPDATE teachers SET tname = ? WHERE teacher_id = ?",
            (payload.full_name.strip(), user_id),
        )
    else:
        cur.execute(
            "UPDATE admins SET aname = ? WHERE admin_id = ?",
            (payload.full_name.strip(), user_id),
        )

    db.commit()
    return {"message": "Profile updated successfully"}


@router.get("/notifications/{user_id}")
def get_notifications(user_id: int, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        """
        SELECT notification_id, text_message AS message, is_read, created_at
        FROM notifications
        WHERE user_id = ?
        ORDER BY created_at DESC
        """,
        (user_id,),
    )
    return {"notifications": rows_to_dicts(cur)}


@router.patch("/notifications/{notification_id}/read")
def mark_notification_read(notification_id: int, db=Depends(get_db)):
    cur = db.cursor()
    cur.execute(
        "UPDATE notifications SET is_read = 1 WHERE notification_id = ?",
        (notification_id,),
    )
    db.commit()
    return {"message": "Marked as read"}