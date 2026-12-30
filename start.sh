#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
if [ "$(id -u)" -eq 0 ]; then
    echo "Run ./start.sh as a normal user, not sudo." >&2
    exit 1
fi
if ! command -v python3 >/dev/null; then
    echo "Python 3 is required." >&2
    exit 1
fi
if [ ! -f frontend/dist/frontend/browser/index.html ]; then
    command -v npm >/dev/null || { echo "Install Node.js 24 LTS and npm to build the frontend." >&2; exit 1; }
    (cd frontend && npm ci && npm run build)
fi
exec python3 backend/server.py "$@"
