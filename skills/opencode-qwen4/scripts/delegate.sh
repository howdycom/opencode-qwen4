#!/usr/bin/env bash
# Run one implementation pass on the local Qwen4 UD-Q4_K_XL server.
# Usage: delegate.sh <repo-dir> <task words...>
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "usage: delegate.sh <repo-dir> <task words...>" >&2
  exit 2
fi

repo="$1"
shift
prompt="$*"

if [[ ! -d "$repo" ]]; then
  echo "not a directory: $repo" >&2
  exit 2
fi

runtime_env="${HOME}/.config/opencode-qwen4/runtime.env"
if [[ ! -f "$runtime_env" ]]; then
  echo "No local Qwen4 runtime. Run install.sh --install from the skill repo." >&2
  exit 1
fi

# shellcheck disable=SC1090
source "$runtime_env"
if [[ -z "${MODEL_ID:-}" || -z "${BASE_URL:-}" ]]; then
  echo "runtime.env is missing MODEL_ID or BASE_URL. Re-run install.sh --install." >&2
  exit 1
fi

if ! curl -fsS --max-time 5 "${BASE_URL}/models" >/dev/null 2>&1; then
  echo "The model server is not responding at ${BASE_URL}." >&2
  echo "Start it and run this again. Nothing was sent to the model." >&2
  exit 1
fi

opencode_bin=""
if command -v opencode >/dev/null 2>&1; then
  opencode_bin="$(command -v opencode)"
elif [[ -x "${HOME}/.opencode/bin/opencode" ]]; then
  opencode_bin="${HOME}/.opencode/bin/opencode"
else
  echo "opencode is not installed. Run install.sh --install from the skill repo." >&2
  exit 1
fi

cd "$repo"

echo "===== BEFORE ====="
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git status --porcelain
else
  echo "(not a git repository)"
fi

set +e
"$opencode_bin" run --standalone --model "$MODEL_ID" --auto "$prompt"
code=$?
set -e

echo "===== OPENCODE EXIT ${code} ====="
echo "===== AFTER ====="
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git status --porcelain
  echo "===== DIFF ====="
  git diff
  echo "===== STAGED ====="
  git diff --cached
  echo "===== UNTRACKED ====="
  git ls-files --others --exclude-standard
else
  echo "(not a git repository; no diff)"
fi

exit "$code"
