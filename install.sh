#!/bin/bash
# Install the importer, desktop host and CLI from this checkout. No sudo.
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" == Linux ]]; then
  exec /usr/bin/python3 -I -B linux/install.py "$@"
fi
if [[ "$(uname -s)" != Darwin ]] || ! /usr/bin/xcode-select -p >/dev/null 2>&1; then
  echo "需要 macOS 14 或更新版本，请先运行 xcode-select --install。" >&2
  exit 1
fi
exec /usr/bin/python3 -I -B scripts/install.py "$@"
