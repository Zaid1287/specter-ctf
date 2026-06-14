# Specter — CTF Challenge (300 pts · Hard)

HTB-style hard web challenge. Single Docker image. Python/Flask stack.

**Theme:** SecretDrop — anonymous whistleblower platform.

**Kill chain:**
```
1. Enumerate → /.git/HEAD (200 OK) → dump with git-dumper
2. git log --all -p -- config.py → find deleted JWT secret in commit history
3. Forge HS256 JWT with role:"admin" using recovered secret
4. POST /admin/template → Jinja2 SSTI confirmed ({{7*7}} = 49)
5. WAF bypass via string-variable splitting → RCE → printenv FLAG
```

## Build & run

```bash
docker build -t specter-ctf .

docker run -d --rm -p 8081:5000 \
  -e FLAG='HTB{your_flag_here}' \
  -e JWT_SECRET='ph4nt4sm!S3cr3t@2025' \
  specter-ctf
```

Or with compose (vars come from host env):
```bash
FLAG='HTB{your_flag_here}' JWT_SECRET='ph4nt4sm!S3cr3t@2025' \
  docker compose up --build -d
```

Browse to **http://localhost:8081**

Both `FLAG` and `JWT_SECRET` are **required** at runtime — the container refuses to start without them. `FLAG` is never written to disk; it lives only in the process environment (recovered via RCE).

## Files

| Path | Role |
|------|------|
| `app/app.py` | Flask app — SSTI sink at `/admin/template`, `.git/` serving route |
| `app/config.py` | Reads `JWT_SECRET` from env (current version — env-var only) |
| `app/templates/admin.html` | Admin announcement preview form (SSTI entry point) |
| `build_git.sh` | Bakes 3-commit git history during `docker build` |
| `init_db.py` | Seeds SQLite DB; admin password randomised each boot |
| `entrypoint.sh` | Guards FLAG + JWT_SECRET, seeds DB, starts gunicorn |
| `WRITEUP.md` | Full step-by-step solution with exact commands |

## Differences from NeonVault (150 pts)

| | NeonVault | Specter |
|---|---|---|
| Points | 150 | 300 |
| Stack | PHP + Apache + SQLite | Python Flask + gunicorn + SQLite |
| Entry hint | robots.txt + HTML comment | None — requires active enumeration |
| First vuln | SQLi auth bypass | Git source disclosure |
| Mid vuln | LFI (php://filter) | JWT HS256 forge (secret from git history) |
| Final vuln | OS command injection | Jinja2 SSTI + WAF filter bypass |
| WAF | None | Blocks `__globals__`, `subprocess`, `eval`, etc. |
| Extra difficulty | — | String-splitting WAF bypass, git archaeology |

See [`WRITEUP.md`](WRITEUP.md) for the full solution.
