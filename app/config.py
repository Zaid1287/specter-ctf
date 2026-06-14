import os

# JWT secret moved to environment variable after security review (JIRA-447)
JWT_SECRET = os.environ.get("JWT_SECRET", "")
DB_PATH = "/app/data/specter.db"
