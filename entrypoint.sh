#!/bin/sh
set -eu

persist=/workspace/.persist
mkdir -p "$persist/venv" "$persist/npm-global/bin" \
         "$persist/cache/npm" "$persist/cache/pip" "$persist/cache/xdg" \
         "$XDG_DATA_HOME" "$XDG_STATE_HOME" \
         "$(dirname "$OVERTCHAT_CONNECTOR_CONFIG")"

# Persistent Python venv (survives container rebuilds). Recreated if a
# previous one was built with a different Python minor version.
venv_py=$(/workspace/.persist/venv/bin/python -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")' 2>/dev/null || true)
sys_py=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')
if [ "$venv_py" != "$sys_py" ]; then
  echo "entrypoint: (re)creating persistent venv for Python $sys_py" >&2
  rm -rf /workspace/.persist/venv
  python3 -m venv /workspace/.persist/venv
  /workspace/.persist/venv/bin/python -m pip install -U pip >&2 || true
fi
export PATH="/workspace/.persist/venv/bin:/workspace/.persist/npm-global/bin:$PATH"
export VIRTUAL_ENV=/workspace/.persist/venv

if [ "$#" -gt 0 ]; then
  exec "$@"
fi

config="$OVERTCHAT_CONNECTOR_CONFIG"
if [ ! -f "$config" ]; then
  echo "entrypoint: no connector config at $config" >&2
  echo "entrypoint: set OVERTCHAT_SERVER_URL and OVERTCHAT_PAIR_CODE, or pair manually:" >&2
  echo "entrypoint:   docker compose -f compose.yml -f compose.sidecar.yml run --rm agent overtchat-connector pair --server <url> --pair-code <code> --allow-insecure-http" >&2
  echo "entrypoint:   docker compose -f compose.yml -f compose.sidecar.yml up -d agent" >&2
  exit 1
fi

exec overtchat-connector run
