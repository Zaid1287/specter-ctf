#!/bin/bash
# Bakes a realistic git history into /app so /.git/ is exploitable.
# Run once during docker build — NOT at runtime.
set -e

cd /app

git init -q
git config user.email "dev@specter.local"
git config user.name  "dev"

# ------------------------------------------------------------------ #
# Save real files (committed to image but not yet to git)            #
# ------------------------------------------------------------------ #
cp app.py     _real_app.py
cp config.py  _real_config.py
mv templates/admin.html _admin_html.bak   # admin.html only appears in commit 3

# ------------------------------------------------------------------ #
# COMMIT 1 — initial scaffold (hardcoded JWT secret)                 #
# ------------------------------------------------------------------ #
cat > config.py << 'PYEOF'
JWT_SECRET = "ph4nt4sm!S3cr3t@2025"
DB_PATH    = "/app/data/specter.db"
PYEOF

# Minimal v1 app — no admin template route yet
cat > app.py << 'PYEOF'
from flask import (Flask, render_template, request, redirect,
                   make_response, send_from_directory)
import sqlite3, hashlib, os, time
import jwt
from config import JWT_SECRET, DB_PATH

app = Flask(__name__, static_folder='static', template_folder='templates')

def get_db():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn

def make_token(username, role):
    return jwt.encode({"sub": username, "role": role, "iat": int(time.time())},
                      JWT_SECRET, algorithm="HS256")

def verify_token(token):
    if not token:
        return None
    try:
        return jwt.decode(token, JWT_SECRET, algorithms=["HS256"])
    except Exception:
        return None

@app.route('/.git/')
@app.route('/.git/<path:path>')
def serve_git(path=''):
    git_dir = os.path.join(app.root_path, '.git')
    return send_from_directory(git_dir, path or 'HEAD')

@app.route('/')
def index():
    return render_template('index.html', user=verify_token(request.cookies.get('token')))

@app.route('/register', methods=['GET', 'POST'])
def register():
    if request.method == 'POST':
        username = request.form.get('username', '').strip()
        password = request.form.get('password', '')
        if not username or not password:
            return render_template('register.html', error='All fields required')
        h = hashlib.sha256(password.encode()).hexdigest()
        try:
            db = get_db()
            db.execute("INSERT INTO users (username,password,role) VALUES (?,?,'user')", [username, h])
            db.commit()
            return redirect('/login?registered=1')
        except sqlite3.IntegrityError:
            return render_template('register.html', error='Username already taken')
    return render_template('register.html')

@app.route('/login', methods=['GET', 'POST'])
def login():
    if request.method == 'POST':
        username = request.form.get('username', '').strip()
        password = request.form.get('password', '')
        h = hashlib.sha256(password.encode()).hexdigest()
        db = get_db()
        row = db.execute("SELECT * FROM users WHERE username=? AND password=?", [username, h]).fetchone()
        if row:
            token = make_token(row['username'], row['role'])
            resp = make_response(redirect('/dashboard'))
            resp.set_cookie('token', token, httponly=True, samesite='Lax')
            return resp
        return render_template('login.html', error='Invalid credentials')
    return render_template('login.html', registered=request.args.get('registered'))

@app.route('/logout')
def logout():
    resp = make_response(redirect('/'))
    resp.delete_cookie('token')
    return resp

@app.route('/dashboard')
def dashboard():
    user = verify_token(request.cookies.get('token'))
    if not user:
        return redirect('/login')
    return render_template('dashboard.html', user=user)

@app.route('/admin')
def admin_panel():
    user = verify_token(request.cookies.get('token'))
    if not user or user.get('role') != 'admin':
        return '<h1>403</h1><p>Admin access required.</p>', 403
    return render_template('admin.html', user=user)

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000)
PYEOF

git add app.py config.py requirements.txt templates/ static/
GIT_COMMITTER_DATE="2025-01-15T09:00:00" GIT_AUTHOR_DATE="2025-01-15T09:00:00" \
git -c commit.gpgsign=false commit -q -m "init: initial application scaffold"

# ------------------------------------------------------------------ #
# COMMIT 2 — security fix: remove hardcoded JWT secret               #
# ------------------------------------------------------------------ #
cat > config.py << 'PYEOF'
import os

# JWT secret moved to environment variable after security review (JIRA-447)
JWT_SECRET = os.environ.get("JWT_SECRET", "")
DB_PATH    = "/app/data/specter.db"
PYEOF

git add config.py
GIT_COMMITTER_DATE="2025-01-22T14:30:00" GIT_AUTHOR_DATE="2025-01-22T14:30:00" \
git -c commit.gpgsign=false commit -q -m "security: remove hardcoded JWT secret (JIRA-447)"

# ------------------------------------------------------------------ #
# COMMIT 3 — new feature: admin announcement template preview        #
# ------------------------------------------------------------------ #
cp _real_app.py   app.py       # real app — has /admin/template SSTI sink
cp _real_config.py config.py   # same env-var version as commit 2
mv _admin_html.bak templates/admin.html
rm -f _real_app.py _real_config.py

git add -A
GIT_COMMITTER_DATE="2025-02-03T11:15:00" GIT_AUTHOR_DATE="2025-02-03T11:15:00" \
git -c commit.gpgsign=false commit -q -m "feat: add admin announcement template preview (JIRA-502)"

chmod -R 755 /app/.git
echo "[build_git] 3-commit history baked OK"
