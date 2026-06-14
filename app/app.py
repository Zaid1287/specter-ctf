from flask import (Flask, render_template, request, redirect,
                   make_response, send_from_directory)
import sqlite3, hashlib, os, time
import jwt
from jinja2 import Environment, BaseLoader
from config import JWT_SECRET, DB_PATH

app = Flask(__name__, static_folder='static', template_folder='templates')

# WAF: block known-dangerous Jinja2 SSTI patterns.
# Splitting strings across variables bypasses this check.
BLOCKED = [
    '__globals__', '__class__', '__mro__', '__subclasses__',
    '__builtins__', '__import__', 'import', 'subprocess',
    'eval', 'exec', 'compile', 'open',
]


# ---------- helpers ----------

def get_db():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn


def make_token(username, role):
    payload = {"sub": username, "role": role, "iat": int(time.time())}
    return jwt.encode(payload, JWT_SECRET, algorithm="HS256")


def verify_token(token):
    if not token:
        return None
    try:
        return jwt.decode(token, JWT_SECRET, algorithms=["HS256"])
    except Exception:
        return None


# ---------- expose .git (dev debug route left in production) ----------

@app.route('/.git/')
@app.route('/.git/<path:path>')
def serve_git(path=''):
    git_dir = os.path.join(app.root_path, '.git')
    return send_from_directory(git_dir, path or 'HEAD')


# ---------- public routes ----------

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
            db.execute(
                "INSERT INTO users (username, password, role) VALUES (?,?,'user')",
                [username, h]
            )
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
        row = db.execute(
            "SELECT * FROM users WHERE username=? AND password=?", [username, h]
        ).fetchone()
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


# ---------- authenticated routes ----------

@app.route('/dashboard')
def dashboard():
    user = verify_token(request.cookies.get('token'))
    if not user:
        return redirect('/login')
    return render_template('dashboard.html', user=user)


# ---------- admin routes ----------

@app.route('/admin')
def admin_panel():
    user = verify_token(request.cookies.get('token'))
    if not user or user.get('role') != 'admin':
        return '<h1>403</h1><p>Admin access required.</p>', 403
    return render_template('admin.html', user=user)


@app.route('/admin/template', methods=['POST'])
def admin_template():
    user = verify_token(request.cookies.get('token'))
    if not user or user.get('role') != 'admin':
        return '<h1>403</h1><p>Admin access required.</p>', 403

    tmpl = request.form.get('template', '')

    for pattern in BLOCKED:
        if pattern in tmpl:
            return render_template(
                'admin.html', user=user,
                error=f"Security policy blocked pattern: '{pattern}'"
            )

    try:
        env = Environment(loader=BaseLoader())
        result = env.from_string(tmpl).render()
        return render_template('admin.html', user=user, output=result)
    except Exception as e:
        return render_template('admin.html', user=user, error=str(e))


if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000)
