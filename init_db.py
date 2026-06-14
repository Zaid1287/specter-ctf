"""
DB bootstrap — runs once per container start via entrypoint.sh.
Lives outside /app/ so it is not in the git repo.
"""
import sqlite3, hashlib, os

DB_PATH = "/app/data/specter.db"
os.makedirs(os.path.dirname(DB_PATH), exist_ok=True)

db = sqlite3.connect(DB_PATH)
db.execute("""
    CREATE TABLE IF NOT EXISTS users (
        id       INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT UNIQUE NOT NULL,
        password TEXT NOT NULL,
        role     TEXT NOT NULL DEFAULT 'user'
    )
""")

# Admin password randomised on every boot — only way in is JWT forgery.
admin_secret = hashlib.sha256(os.urandom(32)).hexdigest()
db.execute(
    "INSERT OR IGNORE INTO users (username, password, role) VALUES (?,?,'admin')",
    ['admin', hashlib.sha256(admin_secret.encode()).hexdigest()]
)
db.commit()
print("[init_db] specter db ready")
