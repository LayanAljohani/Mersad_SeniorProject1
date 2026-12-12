#!/bin/sh
set -eu
TASK_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$TASK_ROOT"
export PYTHONPYCACHEPREFIX="${PYTHONPYCACHEPREFIX:-${TMPDIR:-/tmp}/mersad-pycache}"
task_python="${MERSAD_PYTHON:-$TASK_ROOT/.venv/bin/python}"
if [ ! -x "$task_python" ]; then
  if command -v uv >/dev/null 2>&1; then
    uv venv "$TASK_ROOT/.venv"
    uv pip sync --python "$TASK_ROOT/.venv/bin/python" "$TASK_ROOT/requirements.lock"
  else
    python3 -m venv "$TASK_ROOT/.venv"
    "$TASK_ROOT/.venv/bin/python" -m pip install -r "$TASK_ROOT/requirements.lock"
  fi
  task_python="$TASK_ROOT/.venv/bin/python"
fi
exec "$task_python" -m uvicorn app:app --host "${MERSAD_HOST:-127.0.0.1}" --port "${MERSAD_PORT:-8765}" "$@"
