#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
exec python3 -E -s -B script/package_dmg.py "$@"
