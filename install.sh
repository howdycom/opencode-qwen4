#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
export OPENCODE_QWEN4_INVOKED_AS="$0"
exec "${root}/skills/opencode-qwen4/scripts/install.sh" "$@"
