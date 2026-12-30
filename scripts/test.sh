#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
find auditor scripts -name '*.sh' -exec bash -n {} \;
bash auditor/tests/run_tests.sh
python3 -m unittest backend.test_server -v
if [ -d frontend/node_modules ]; then
    (cd frontend && npm test -- --watch=false)
else
    echo "Angular source tests require: cd frontend && npm ci && npm test -- --watch=false"
fi
