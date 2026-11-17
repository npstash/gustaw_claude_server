#!/usr/bin/env bash
# Tests of the Claude server (DESIGN.md, section 9.4). update.sh builds and runs the container.
#   run.sh test [pytest args]   in a venv: install the dev requirements and run the tests (CI)
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$dir"

venv() {
    local py=python3.12
    command -v "$py" >/dev/null 2>&1 || py=python3
    [[ -x .venv/bin/python ]] || "$py" -m venv .venv
    # The bytecode caches of each Python of the runtime go into .local_assets/ (rule tests-and-ci).
    .venv/bin/python -c 'import pathlib, sys, sysconfig; pathlib.Path(sysconfig.get_paths()["purelib"], "local-assets-pycache.pth").write_text(f"import sys; sys.pycache_prefix = {sys.argv[1]!r}\n")' "$dir/.local_assets/pycache"
    if ! cmp -s requirements.txt .venv/requirements.txt 2>/dev/null; then
        .venv/bin/python -m pip install --quiet --upgrade pip
        .venv/bin/python -m pip install --quiet -r requirements.txt
        cp requirements.txt .venv/requirements.txt
    fi
}

case "${1:-}" in
    test)
        shift
        venv
        .venv/bin/python -m pip install --quiet -r requirements-dev.txt
        exec .venv/bin/python -m pytest tests "$@" ;;
    *)
        echo "usage: run.sh test [pytest args]; update.sh builds and runs the container" >&2
        exit 2 ;;
esac
