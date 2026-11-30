"""
Central configuration. Every value can be overridden in Backend/.env
(see .env.example). Defaults match the local development setup.
"""

import os
import secrets
from pathlib import Path

from dotenv import load_dotenv

BACKEND_DIR = Path(__file__).resolve().parent.parent
PROJECT_DIR = BACKEND_DIR.parent

load_dotenv(BACKEND_DIR / ".env")

DAILY_STREAK_GOAL_SECONDS = int(os.getenv("DAILY_STREAK_GOAL_SECONDS", 900))


def _env(name: str, default: str = "") -> str:
    value = os.getenv(name)
    return value if value not in (None, "") else default


def _load_jwt_secret() -> str:
    """Use JWT_SECRET from .env, otherwise a random secret persisted locally
    so sign-ins survive server restarts during development."""
    configured = _env("JWT_SECRET")
    if configured:
        return configured
    secret_file = BACKEND_DIR / ".jwt_secret"
    if secret_file.exists():
        return secret_file.read_text(encoding="utf-8").strip()
    generated = secrets.token_urlsafe(48)
    secret_file.write_text(generated, encoding="utf-8")
    return generated


class Settings:
    # --- SQL Server ---
    db_driver = _env("DB_DRIVER", "ODBC Driver 18 for SQL Server")
    db_server = _env("DB_SERVER", r"localhost\MSSQLSERVER01")
    db_name = _env("DB_NAME", "CURIO_CORTEX_DB_DRAFT")
    db_user = _env("DB_USER")  # empty -> Windows authentication
    db_password = _env("DB_PASSWORD")

    # --- Auth ---
    jwt_secret = _load_jwt_secret()
    jwt_algorithm = "HS256"
    jwt_expiry_hours = int(_env("JWT_EXPIRY_HOURS", "168"))
    password_reset_minutes = 15
    password_reset_resend_seconds = 60

    # --- LLM (Ollama) ---
    ollama_host = _env("OLLAMA_HOST", "ollama_base_url")
    ollama_model = _env("OLLAMA_MODEL", "qwen2.5:3b")   
    ollama_num_ctx = int(_env("OLLAMA_NUM_CTX", "2048"))

    # --- Files ---
    upload_dir = Path(_env("UPLOAD_DIR", str(BACKEND_DIR / "uploads")))
    chroma_dir = Path(_env("CHROMA_DIR", str(BACKEND_DIR / "chroma_db")))
    max_upload_mb = int(_env("MAX_UPLOAD_MB", "200"))

    # --- Web ---
    frontend_origins = [
        o.strip() for o in _env("FRONTEND_ORIGINS", "http://localhost:3000,http://127.0.0.1:3000").split(",") if o.strip()
    ]


settings = Settings()
settings.upload_dir.mkdir(parents=True, exist_ok=True)
(settings.upload_dir / "materials").mkdir(exist_ok=True)
(settings.upload_dir / "chat").mkdir(exist_ok=True)