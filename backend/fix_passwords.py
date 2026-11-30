import os
import pyodbc
from dotenv import load_dotenv
from passlib.context import CryptContext

# Load database credentials from backend/.env
load_dotenv(os.path.join(os.path.dirname(__file__), ".env"))

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

SERVER = os.getenv("DB_SERVER", "localhost")
DATABASE = os.getenv("DB_NAME", "CURIO_CORTEX_DB_DRAFT")
DRIVER = os.getenv("DB_DRIVER", "ODBC Driver 17 for SQL Server")

conn_str = (
    f"DRIVER={{{DRIVER}}};"
    f"SERVER={SERVER};"
    f"DATABASE={DATABASE};"
    "Trusted_Connection=yes;"
    "TrustServerCertificate=yes;"
)
conn = pyodbc.connect(conn_str)
cur = conn.cursor()

cur.execute("SELECT user_id, email, password_hash FROM dbo.users")
rows = cur.fetchall()

updated_count = 0

for user_id, email, current_val in rows:
    if not current_val:
        continue

    # Match both '$2b$12$...' (no spaces) and '$2b $12$ ...' (with spaces)
    # Real bcrypt hashes are always 60 characters long; placeholders are shorter
    if len(current_val) < 60 and current_val.startswith("$2b"):
        # Strip '$2b$12$' or '$2b $12$ ' to extract the plain-text password
        plain_password = (
            current_val.replace("$2b$12$", "")
            .replace("$2b $12$", "")
            .strip()
        )
        real_bcrypt_hash = pwd_context.hash(plain_password)

        cur.execute(
            "UPDATE dbo.users SET password_hash = ? WHERE user_id = ?",
            (real_bcrypt_hash, user_id),
        )
        updated_count += 1

conn.commit()
cur.close()
conn.close()
print(f"\nDone! Converted {updated_count} accounts to real bcrypt hashes.")