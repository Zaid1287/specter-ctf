FROM python:3.12-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends git \
    && rm -rf /var/lib/apt/lists/*

# App source
COPY app/         /app/
COPY init_db.py   /init_db.py
COPY build_git.sh /usr/local/bin/build_git.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh

RUN pip install --no-cache-dir -r /app/requirements.txt

# Bake the 3-commit git history that makes /.git/ exploitable
RUN chmod +x /usr/local/bin/build_git.sh /usr/local/bin/entrypoint.sh \
    && /usr/local/bin/build_git.sh

RUN mkdir -p /app/data && chmod -R 755 /app

# ---------------------------------------------------------------
# Runtime secrets — supplied at `docker run` time.
# No defaults: container refuses to start without both vars.
#
#   docker run -e FLAG='HTB{...}' -e JWT_SECRET='ph4nt4sm!S3cr3t@2025' ...
#
# JWT_SECRET must match the value in git history (that's the puzzle).
# ---------------------------------------------------------------
ENV FLAG=""
ENV JWT_SECRET=""

EXPOSE 5000
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
