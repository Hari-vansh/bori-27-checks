#!/usr/bin/env bash
set -euo pipefail
# Build before the controller gets credentials. Never accept build inputs from a request.
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
curl --fail --silent --show-error --retry 3 --max-time 90 \
  https://www.sqlite.org/2026/sqlite-amalgamation-3550000.zip -o sqlite.zip
python3 -I -B - <<'PY'
from hashlib import sha3_256
from pathlib import Path
from zipfile import ZipFile
archive = Path("sqlite.zip")
if sha3_256(archive.read_bytes()).hexdigest() != "d1ae05ff834bde94ce8d795034d3727ea12fae09711b96703539ba580b824214":
    raise SystemExit("SQLite archive mismatch")
with ZipFile(archive) as z:
    Path("sqlite3.c").write_bytes(z.read("sqlite-amalgamation-3550000/sqlite3.c"))
PY
gcc -O1 -fPIC -shared -DSQLITE_THREADSAFE=1 -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_COLUMN_METADATA \
    -Wl,-soname,libsqlite3.so.0 -o libsqlite3.so.0 sqlite3.c -ldl -lpthread -lm
docker build -t offline-checks:local -f - . <<'DOCKER'
FROM python:3.12-slim@sha256:df5f432ededef71dda688441d1e57f631b2427541ac6cce5cf65da41745d3f76
RUN apt-get update -qq && apt-get install -y --no-install-recommends chromium fonts-noto-core && rm -rf /var/lib/apt/lists/*
ENV CHECK_BROWSER=/usr/bin/chromium
COPY libsqlite3.so.0 /opt/sqlite/
ENV LD_LIBRARY_PATH=/opt/sqlite
RUN python -m pip install --no-cache-dir --disable-pip-version-check --only-binary=:all: fastapi==0.141.1 uvicorn==0.52.1 python-multipart==0.0.32 httpx==0.28.1 playwright==1.60.0
RUN python -I -c "import sqlite3, fastapi, uvicorn, python_multipart, httpx; assert sqlite3.sqlite_version_info == (3,55,0); sqlite3.connect(':memory:').execute('CREATE VIRTUAL TABLE probe USING fts5(content)')"
DOCKER
