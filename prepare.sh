#!/usr/bin/env bash
set -euo pipefail
# Build before the controller gets credentials. Never accept build inputs from a request.
profile=default
if grep -Eq '^[0-9a-f]{32} [0-9a-f]{64} qwen(-eval)?$' REQUEST; then profile=qwen; fi
evaluation=0
if grep -Eq '^[0-9a-f]{32} [0-9a-f]{64} qwen-eval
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

if [[ "$profile" == qwen ]]; then
  mkdir -p runtime/bin
  fetch() {
    curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 --max-time 240 "$1" -o "$2"
    printf '%s  %s\n' "$3" "$2" | sha256sum --check -
  }
  fetch https://github.com/ggml-org/llama.cpp/releases/download/b13743/llama-b13743-bin-ubuntu-x64.tar.gz \
    llama.tar.gz 910db3430bca5f117d9e559f05e361923911def07921426b2fb33f7c6d02b568
  tar -xzf llama.tar.gz --strip-components=1 -C runtime/bin
  test -x runtime/bin/llama-server
  fetch https://huggingface.co/Qwen/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q8_0.gguf \
    runtime/qwen.gguf 9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031
  docker build --build-arg EVALUATION="$evaluation" -t offline-checks:local -f - runtime <<'DOCKER'
FROM offline-checks:local
RUN apt-get update -qq && apt-get install -y --no-install-recommends libgomp1 libcurl4 && rm -rf /var/lib/apt/lists/*
COPY bin/ /opt/llama/
ENV CHECK_QWEN=/opt/qwen.gguf CHECK_LLAMA=/opt/llama/llama-server
RUN LD_LIBRARY_PATH=/opt/llama /opt/llama/llama-server --version
COPY qwen.gguf /opt/
ARG EVALUATION=0
ENV CHECK_EVALUATION=$EVALUATION
DOCKER
fi
 REQUEST; then evaluation=1; fi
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

if [[ "$profile" == qwen ]]; then
  mkdir -p runtime/bin
  fetch() {
    curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 --max-time 240 "$1" -o "$2"
    printf '%s  %s\n' "$3" "$2" | sha256sum --check -
  }
  fetch https://github.com/ggml-org/llama.cpp/releases/download/b13743/llama-b13743-bin-ubuntu-x64.tar.gz \
    llama.tar.gz 910db3430bca5f117d9e559f05e361923911def07921426b2fb33f7c6d02b568
  tar -xzf llama.tar.gz --strip-components=1 -C runtime/bin
  test -x runtime/bin/llama-server
  fetch https://huggingface.co/Qwen/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q8_0.gguf \
    runtime/qwen.gguf 9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031
  docker build -t offline-checks:local -f - runtime <<'DOCKER'
FROM offline-checks:local
RUN apt-get update -qq && apt-get install -y --no-install-recommends libgomp1 libcurl4 && rm -rf /var/lib/apt/lists/*
COPY bin/ /opt/llama/
ENV CHECK_QWEN=/opt/qwen.gguf CHECK_LLAMA=/opt/llama/llama-server
RUN LD_LIBRARY_PATH=/opt/llama /opt/llama/llama-server --version
COPY qwen.gguf /opt/
DOCKER
fi
