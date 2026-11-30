


import os
from pathlib import Path
import pyodbc
from dotenv import load_dotenv

pyodbc.pooling = True

load_dotenv(Path(__file__).resolve().parent / ".env")

SERVER = os.getenv("DB_SERVER", "localhost")
DATABASE = os.getenv("DB_NAME", "CURIO_CORTEX_DB_DRAFT")
DRIVER = os.getenv("DB_DRIVER", "ODBC Driver 17 for SQL Server")


def _odbc_value(value: str) -> str:
    return "{" + value.replace("}", "}}") + "}"


_auth = (
    f"UID={_odbc_value(os.getenv('DB_USER', ''))};"
    f"PWD={_odbc_value(os.getenv('DB_PASSWORD', ''))};"
    if os.getenv("DB_USER")
    else "Trusted_Connection=yes;"
)
CONN_STR = (
    f"DRIVER={{{DRIVER}}};"
    f"SERVER={SERVER};"
    f"DATABASE={DATABASE};"
    f"{_auth}"
    "Connect Timeout=5;"
    "TrustServerCertificate=yes;"
)


def connect_db():
    return pyodbc.connect(CONN_STR)


def get_db():
    conn = connect_db()
    try:
        yield conn
    finally:
        conn.close()


def rows_to_dicts(cursor) -> list[dict]:
    if not cursor.description:
        return []
    columns = [col[0] for col in cursor.description]
    return [dict(zip(columns, row)) for row in cursor.fetchall()]


def row_to_dict(cursor) -> dict | None:
    if not cursor.description:
        return None
    row = cursor.fetchone()
    if not row:
        return None
    columns = [col[0] for col in cursor.description]
    return dict(zip(columns, row))