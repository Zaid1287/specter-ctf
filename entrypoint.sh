#!/bin/bash
set -e

if [ -z "${FLAG:-}" ]; then
    echo "[entrypoint] ERROR: FLAG env var not set." >&2
    echo "[entrypoint] Run: docker run -e FLAG='HTB{...}' -p 8081:5000 specter-ctf" >&2
    exit 1
fi

if [ -z "${JWT_SECRET:-}" ]; then
    echo "[entrypoint] ERROR: JWT_SECRET env var not set." >&2
    exit 1
fi

export FLAG
export JWT_SECRET

python3 /init_db.py

exec gunicorn \
    --bind 0.0.0.0:5000 \
    --workers 1 \
    --timeout 120 \
    --chdir /app \
    app:app
