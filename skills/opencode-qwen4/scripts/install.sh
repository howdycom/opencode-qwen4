#!/usr/bin/env bash
# Check whether this computer can run Qwen4-35B-A3B UD-Q4_K_XL, then stop.
# Install only after a later --install and an explicit YES.
# Ollama 0.40.21+ is the server when it is installed. Otherwise llama.cpp.
set -euo pipefail

SKILL_DIR="$(cd "$(dirname "$0")/.." && pwd)"
INVOKED="${OPENCODE_QWEN4_INVOKED_AS:-$0}"
SETUP_MD="${SKILL_DIR}/references/setup.md"
MODELFILE="${SKILL_DIR}/assets/Modelfile"
OLLAMA_TEMPLATE="${SKILL_DIR}/assets/opencode.json"
LLAMA_TEMPLATE="${SKILL_DIR}/assets/opencode-llama.json"

OLLAMA_TAG="qwen4-35b:ud-q4_k_xl"
OLLAMA_FROM="hf.co/unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_XL"
OLLAMA_MODEL_ID="ollama/${OLLAMA_TAG}"
LLAMA_ALIAS="qwen4-35b-ud-q4_k_xl"
LLAMA_MODEL_ID="llamacpp/${LLAMA_ALIAS}"
HF_SPEC="unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_XL"
CONTEXT_LENGTH="32768"
OLLAMA_BIND="0.0.0.0:11434"
LLAMA_PORT="8094"
LLAMA_BIND="0.0.0.0"
MIN_OLLAMA="0.40.21"
STATE_DIR="${HOME}/.config/opencode-qwen4"
LLAMA_SRC="${HOME}/.local/share/opencode-qwen4/llama.cpp"

VERDICT=""
REASON=""
RUNTIME=""
RUNTIME_NOTE=""

usage() {
  cat <<'EOF'
Usage:
  install.sh
      Check whether this computer can run Qwen4-35B-A3B UD-Q4_K_XL, print
      the verdict, and stop.

  install.sh --install [--yes] [--allow-slow] [--ollama|--llama-cpp]
      Check, then install the runtime, the quant, OpenCode, and the skill
      links. A terminal must type YES unless --yes is set. The recommended
      minimum is 32 GB Apple unified memory, or 24 GB of discrete GPU
      memory, plus 40 GB free disk. Hardware under that minimum needs
      --allow-slow and will be too slow to use properly.
      Ollama is used when it is 0.40.21 or newer. Otherwise llama.cpp is
      built and served on port 8094. --ollama or --llama-cpp forces one.

  install.sh --client http://HOST:11434 --install [--yes]
      Install OpenCode pointed at an existing host. Port 8094 is llama.cpp.
      Does not pull the model.

  install.sh --link
      Link this skill into the Claude Code, Grok, and Codex skill directories.
      OpenCode and Muse Code scan those directories too.

The check does not call a model and does not change the computer.
EOF
}

gib() {
  awk -v m="$1" 'BEGIN { printf "%.1f GiB", m / 1024 }'
}

print_lan_warning() {
  awk '
    $0 == "## LAN" { show = 1; next }
    show && /^## / { exit }
    show { print }
  ' "$SETUP_MD"
}

version_ge() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    n = split(a, A, ".")
    m = split(b, B, ".")
    len = n > m ? n : m
    for (i = 1; i <= len; i++) {
      x = A[i] + 0
      y = B[i] + 0
      if (x > y) exit 0
      if (x < y) exit 1
    }
    exit 0
  }'
}

evaluate_numbers() {
  local kind="$1"
  local mem="$2"
  local ram="$3"
  local disk="$4"
  local present="$5"
  local disk_need=40960

  VERDICT=""
  REASON=""
  if [[ "$present" -eq 1 ]]; then
    disk_need=2048
  fi
  if [[ "$disk" -lt "$disk_need" ]]; then
    VERDICT="CANNOT"
    if [[ "$present" -eq 1 ]]; then
      REASON="Free disk is below 2 GiB."
    else
      REASON="Free disk is below 40 GiB. The quant download is about 36 GiB."
    fi
    return
  fi

  case "$kind" in
    apple)
      if [[ "$mem" -ge 32768 ]]; then
        VERDICT="CAN"
        REASON="Apple unified memory meets the 32 GiB recommended minimum."
      elif [[ "$mem" -ge 24576 ]]; then
        VERDICT="SLOW"
        REASON="Apple unified memory is under the 32 GiB recommended minimum for UD-Q4_K_XL. The model will be too slow to use properly."
      else
        VERDICT="CANNOT"
        REASON="Apple unified memory is under 24 GiB. The hot experts do not fit once the engram is left on disk."
      fi
      ;;
    vram)
      # 22 GiB. Cards sold as 24 GB usually report about 22.5–24 GiB.
      # Idle experts and the engram are not all in VRAM.
      if [[ "$mem" -ge 22528 ]]; then
        VERDICT="CAN"
        REASON="GPU memory meets the 24 GB recommended minimum. Idle experts and the engram stay off the GPU."
      elif [[ "$mem" -ge 16384 || "$ram" -ge 32768 ]]; then
        VERDICT="SLOW"
        REASON="GPU memory is under the 24 GB recommended minimum. Too many experts will sit in host RAM, and the model will be too slow to use properly."
      else
        VERDICT="CANNOT"
        REASON="GPU memory is under 16 GiB and system RAM is under 32 GiB. The hot experts do not fit."
      fi
      ;;
    cpu)
      if [[ "$mem" -ge 32768 ]]; then
        VERDICT="SLOW"
        REASON="No GPU memory was found. A CPU-only run is under the recommended minimum and too slow to use properly."
      else
        VERDICT="CANNOT"
        REASON="No GPU memory was found, and system RAM is under 32 GiB. The hot experts do not fit."
      fi
      ;;
    *)
      VERDICT="UNKNOWN"
      REASON="Memory for the model could not be read."
      ;;
  esac
}

self_test() {
  local fail=0
  expect() {
    local kind="$1" mem="$2" ram="$3" disk="$4" present="$5" want="$6"
    evaluate_numbers "$kind" "$mem" "$ram" "$disk" "$present"
    if [[ "$VERDICT" != "$want" ]]; then
      echo "FAIL kind=${kind} mem=${mem} ram=${ram} disk=${disk} present=${present} got=${VERDICT} want=${want}" >&2
      fail=1
    fi
  }
  expect_ver() {
    local a="$1" b="$2" want="$3" got=1
    if version_ge "$a" "$b"; then
      got=0
    fi
    if [[ "$got" != "$want" ]]; then
      echo "FAIL version_ge ${a} >= ${b} got=${got} want=${want}" >&2
      fail=1
    fi
  }
  expect apple 49152 49152 72951 0 CAN
  expect apple 32768 32768 40960 0 CAN
  expect apple 32768 32768 40959 0 CANNOT
  expect apple 36864 36864 50000 0 CAN
  expect apple 24576 24576 50000 0 SLOW
  expect apple 24575 24575 50000 0 CANNOT
  expect apple 16384 16384 50000 0 CANNOT
  expect apple 49152 49152 1000 0 CANNOT
  expect apple 49152 49152 2048 1 CAN
  expect apple 49152 49152 2047 1 CANNOT
  expect vram 24576 32768 50000 0 CAN
  expect vram 22528 16384 50000 0 CAN
  expect vram 22527 65536 50000 0 SLOW
  expect vram 16384 16384 50000 0 SLOW
  expect vram 8192 32768 50000 0 SLOW
  expect vram 8192 16384 50000 0 CANNOT
  expect cpu 65536 65536 50000 0 SLOW
  expect cpu 32768 32768 50000 0 SLOW
  expect cpu 32767 32767 50000 0 CANNOT
  expect unknown 0 0 50000 0 UNKNOWN
  expect unknown 0 0 1000 0 CANNOT
  expect_ver 0.40.21 0.40.21 0
  expect_ver 0.40.22 0.40.21 0
  expect_ver 0.41.0 0.40.21 0
  expect_ver 1.0.0 0.40.21 0
  expect_ver 0.40.20 0.40.21 1
  expect_ver 0.39.0 0.40.21 1
  expect_lan() {
    local name="$1" port="$2" want="$3" got=1
    if is_lan_listen_name "$name" "$port"; then
      got=0
    fi
    if [[ "$got" != "$want" ]]; then
      echo "FAIL lan name=${name} port=${port} got=${got} want=${want}" >&2
      fail=1
    fi
  }
  expect_lan '*:11434' 11434 0
  expect_lan '0.0.0.0:11434' 11434 0
  expect_lan '[::]:11434' 11434 0
  expect_lan '*:8094' 8094 0
  expect_lan '127.0.0.1:11434' 11434 1
  expect_lan '[::1]:11434' 11434 1
  expect_lan '*:114340' 11434 1
  expect_lan '*:11434' 8094 1
  rocm_sample=$'GPU[0]\t\t: VRAM Total Memory (B): 25769803776\nGPU[0]\t\t: VRAM Total Used Memory (B): 445583360'
  rocm_got="$(printf '%s\n' "$rocm_sample" | rocm_vram_bytes)"
  if [[ "$rocm_got" != "25769803776" ]]; then
    echo "FAIL rocm bytes got=${rocm_got} want=25769803776" >&2
    fail=1
  fi
  rocm_got="$(printf '%s\n' 'VRAM Total Memory: 24576 MiB' | rocm_vram_bytes)"
  if [[ "$rocm_got" != "24576" ]]; then
    echo "FAIL rocm mib-line got=${rocm_got} want=24576" >&2
    fail=1
  fi
  if ! model_alias_listed '{"data":[{"id":"qwen4-35b-ud-q4_k_xl"}]}'; then
    echo "FAIL model alias was not recognized" >&2
    fail=1
  fi
  if model_alias_listed '{"error":{"message":"Loading model","code":503}}'; then
    echo "FAIL loading body counted as ready" >&2
    fail=1
  fi
  if model_alias_listed ''; then
    echo "FAIL empty body counted as ready" >&2
    fail=1
  fi
  if [[ "$fail" -ne 0 ]]; then
    exit 1
  fi
  echo "self-test ok"
}

is_lan_listen_name() {
  local name="$1" port="$2"
  [[ "$name" == "*:${port}" || "$name" == "0.0.0.0:${port}" || "$name" == "[::]:${port}" ]]
}

# rocm-smi prints "GPU[0] : VRAM Total Memory (B): <bytes>". The byte count
# is the last colon-separated field. "VRAM Total Used Memory" is a different row.
rocm_vram_bytes() {
  awk -F: '
    /VRAM Total Used Memory/ { next }
    /VRAM Total Memory/ {
      gsub(/[^0-9]/, "", $NF)
      n = $NF + 0
      if (n > m) m = n
    }
    END { print m + 0 }
  '
}

HW_KIND="unknown"
HW_MEM_MIB=0
HW_RAM_MIB=0
HW_DISK_MIB=0
HW_MODEL_PRESENT=0
HW_PROCESSOR="unknown"
HW_OS="$(uname -s)"

max_mib_from_lines() {
  awk 'BEGIN { m = 0 } { n = $1 + 0; if (n > m) m = n } END { print m + 0 }'
}

ollama_version() {
  ollama --version 2>/dev/null | awk '{ print $NF }' | sed 's/[^0-9.].*$//'
}

ollama_ok() {
  local ver=""
  command -v ollama >/dev/null 2>&1 || return 1
  ver="$(ollama_version)"
  [[ -n "$ver" ]] || return 1
  version_ge "$ver" "$MIN_OLLAMA"
}

model_present() {
  local name="" listed="" found=""
  HW_MODEL_PRESENT=0
  if command -v ollama >/dev/null 2>&1; then
    listed="$(ollama list 2>/dev/null | awk 'NR > 1 { print $1 }' || true)"
    while IFS= read -r name; do
      if [[ "$name" == "$OLLAMA_TAG" || "$name" == "$OLLAMA_FROM" ]]; then
        HW_MODEL_PRESENT=1
        return
      fi
    done <<<"$listed"
  fi
  if [[ -d "${HOME}/.cache/huggingface/hub/models--unsloth--Qwen4-35B-A3B-GGUF" ]]; then
    found="$(find "${HOME}/.cache/huggingface/hub/models--unsloth--Qwen4-35B-A3B-GGUF" -name '*UD-Q4_K_XL*.gguf' -print -quit 2>/dev/null || true)"
    if [[ -n "$found" ]]; then
      HW_MODEL_PRESENT=1
    fi
  fi
}

detect_hardware() {
  local brand="" ram_kib="" vram_mib="" rocm_bytes="" disk_mib=""

  HW_OS="$(uname -s)"
  if [[ "$HW_OS" == "Darwin" ]]; then
    brand="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || true)"
    HW_PROCESSOR="${brand:-unknown}"
    HW_MEM_MIB="$(( $(sysctl -n hw.memsize) / 1024 / 1024 ))"
    HW_RAM_MIB="$HW_MEM_MIB"
  else
    HW_PROCESSOR="$(uname -m)"
    if [[ -r /proc/meminfo ]]; then
      ram_kib="$(awk '/MemTotal/ { print $2; exit }' /proc/meminfo)"
      if [[ -n "$ram_kib" ]]; then
        HW_RAM_MIB="$(( ram_kib / 1024 ))"
        HW_MEM_MIB="$HW_RAM_MIB"
      fi
    fi
  fi

  if command -v nvidia-smi >/dev/null 2>&1; then
    vram_mib="$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null | max_mib_from_lines || true)"
  fi
  if [[ -z "${vram_mib:-}" || "${vram_mib:-0}" -eq 0 ]]; then
    if command -v rocm-smi >/dev/null 2>&1; then
      rocm_bytes="$(rocm-smi --showmeminfo vram 2>/dev/null | rocm_vram_bytes || true)"
      if [[ -n "$rocm_bytes" && "$rocm_bytes" -gt 0 ]]; then
        vram_mib="$(( rocm_bytes / 1024 / 1024 ))"
      fi
    fi
  fi

  if [[ "$HW_OS" == "Darwin" && "$brand" == *Apple* ]]; then
    HW_KIND="apple"
  elif [[ -n "${vram_mib:-}" && "$vram_mib" -gt 0 ]]; then
    HW_KIND="vram"
    HW_MEM_MIB="$vram_mib"
  elif [[ "$HW_RAM_MIB" -gt 0 ]]; then
    HW_KIND="cpu"
    HW_MEM_MIB="$HW_RAM_MIB"
  else
    HW_KIND="unknown"
    HW_MEM_MIB=0
  fi

  disk_mib="$(df -m "$HOME" | awk 'NR == 2 { print $4 }')"
  HW_DISK_MIB="${disk_mib:-0}"
  model_present
}

choose_runtime() {
  RUNTIME=""
  RUNTIME_NOTE=""
  if [[ "$force_llama" -eq 1 && "$force_ollama" -eq 1 ]]; then
    echo "Use only one of --ollama and --llama-cpp." >&2
    exit 2
  fi
  if [[ "$force_llama" -eq 1 ]]; then
    RUNTIME="llama"
    RUNTIME_NOTE="llama.cpp was requested with --llama-cpp."
    return
  fi
  if [[ "$force_ollama" -eq 1 ]]; then
    if ! ollama_ok; then
      echo "Ollama 0.40.21 or newer is not available, so --ollama cannot run Qwen4." >&2
      exit 1
    fi
    RUNTIME="ollama"
    RUNTIME_NOTE="Ollama was requested with --ollama."
    return
  fi
  if ollama_ok; then
    RUNTIME="ollama"
    RUNTIME_NOTE="Ollama $(ollama_version) is installed and can run Qwen4."
    return
  fi
  RUNTIME="llama"
  if command -v ollama >/dev/null 2>&1; then
    RUNTIME_NOTE="Ollama is older than ${MIN_OLLAMA}, so llama.cpp will serve the quant."
  else
    RUNTIME_NOTE="Ollama is not installed, so llama.cpp will serve the quant."
  fi
}

memory_label() {
  case "$HW_KIND" in
    apple) printf '%s unified\n' "$(gib "$HW_MEM_MIB")" ;;
    vram) printf '%s GPU\n' "$(gib "$HW_MEM_MIB")" ;;
    cpu) printf '%s system RAM, no GPU memory found\n' "$(gib "$HW_MEM_MIB")" ;;
    *) printf 'not found\n' ;;
  esac
}

verdict_label() {
  case "$VERDICT" in
    CAN) printf 'CAN RUN\n' ;;
    SLOW) printf 'CAN RUN SLOWLY\n' ;;
    CANNOT) printf 'CANNOT RUN\n' ;;
    *) printf 'CANNOT TELL\n' ;;
  esac
}

runtime_label() {
  case "$RUNTIME" in
    ollama) printf 'Ollama\n' ;;
    llama) printf 'llama.cpp\n' ;;
    *) printf 'not chosen\n' ;;
  esac
}

model_id_for_runtime() {
  case "$1" in
    ollama) printf '%s\n' "$OLLAMA_MODEL_ID" ;;
    llama) printf '%s\n' "$LLAMA_MODEL_ID" ;;
    *) printf '\n' ;;
  esac
}

print_report() {
  echo "OpenCode + Qwen4 35B-A3B UD-Q4_K_XL"
  echo
  echo "Computer: $(hostname -s 2>/dev/null || hostname)"
  echo "OS: ${HW_OS}"
  echo "Processor: ${HW_PROCESSOR}"
  echo "Memory for the model: $(memory_label)"
  if [[ "$HW_RAM_MIB" -gt 0 ]]; then
    echo "System RAM: $(gib "$HW_RAM_MIB")"
  else
    echo "System RAM: not found"
  fi
  echo "Free disk: $(gib "$HW_DISK_MIB")"
  if [[ "$HW_MODEL_PRESENT" -eq 1 ]]; then
    echo "Quant already installed: yes"
  else
    echo "Quant already installed: no"
  fi
  echo "Runtime: $(runtime_label)"
  echo "$RUNTIME_NOTE"
  echo
  cat "${SKILL_DIR}/references/hardware.md"
  echo
  echo "Verdict: $(verdict_label)"
  echo "$REASON"
}

next_step_host() {
  case "$VERDICT" in
    CAN)
      echo
      echo "Nothing was changed."
      echo "Install with: ${INVOKED} --install"
      ;;
    SLOW)
      echo
      echo "Nothing was changed. This computer is under the recommended minimum and will be too slow to use properly."
      echo "Override only if you accept that: ${INVOKED} --install --allow-slow"
      ;;
    *)
      echo
      echo "Nothing was installed."
      ;;
  esac
}

confirm_install() {
  local answer=""
  if [[ "$assume_yes" -eq 1 ]]; then
    return 0
  fi
  if [[ ! -r /dev/tty ]]; then
    echo "No terminal. Re-run with --yes after you have read the verdict." >&2
    exit 1
  fi
  printf 'Type YES to install: ' >/dev/tty
  read -r answer </dev/tty
  if [[ "$answer" != "YES" ]]; then
    echo "Stopped. Nothing was installed."
    exit 1
  fi
}

host_install_allowed() {
  case "$VERDICT" in
    CAN) return 0 ;;
    SLOW)
      if [[ "$allow_slow" -eq 1 ]]; then
        return 0
      fi
      echo
      echo "Stopped. This computer is under the recommended minimum and will be too slow to use properly."
      echo "Override only if you accept that: ${INVOKED} --install --allow-slow"
      exit 3
      ;;
    *)
      echo
      echo "Stopped. This computer was not cleared to run ${HF_SPEC}."
      echo "Nothing was installed."
      exit 1
      ;;
  esac
}

normalize_base() {
  local u="${1%/}"
  case "$u" in
    http://*|https://*) ;;
    *) u="http://${u}" ;;
  esac
  case "$u" in
    */v1) printf '%s\n' "$u" ;;
    *) printf '%s\n' "${u}/v1" ;;
  esac
}

probe_client_runtime() {
  local root="${1%/}"
  root="${root%/v1}"
  if curl -fsS --max-time 5 "${root}/api/version" >/dev/null 2>&1; then
    printf 'ollama\n'
    return
  fi
  if curl -fsS --max-time 5 "${root}/api/tags" >/dev/null 2>&1; then
    printf 'ollama\n'
    return
  fi
  case "$root" in
    *:11434|*:11434/*) printf 'ollama\n' ;;
    *) printf 'llama\n' ;;
  esac
}

require_command_or_install_ollama() {
  if command -v ollama >/dev/null 2>&1; then
    return 0
  fi
  if [[ "$HW_OS" == "Darwin" ]]; then
    if command -v brew >/dev/null 2>&1; then
      brew install --cask ollama
    else
      echo "Install Ollama 0.40.21 or newer from https://ollama.com/download and re-run." >&2
      exit 1
    fi
  else
    curl -fsSL https://ollama.com/install.sh | sh
  fi
  if ! ollama_ok; then
    echo "Ollama is still missing, or it is older than ${MIN_OLLAMA}." >&2
    exit 1
  fi
}

create_ollama_model() {
  if ollama show "$OLLAMA_TAG" >/dev/null 2>&1; then
    echo "${OLLAMA_TAG} is already installed."
    return 0
  fi
  echo "Creating ${OLLAMA_TAG} from ${OLLAMA_FROM} (about 36 GiB)..."
  if ! ollama create "$OLLAMA_TAG" -f "$MODELFILE"; then
    echo "Ollama could not import ${OLLAMA_FROM}." >&2
    echo "The quant is a split GGUF. This Ollama build cannot pull sharded GGUF from the registry." >&2
    return 1
  fi
}

write_macos_ollama_ensure() {
  local dir="$STATE_DIR"
  local script="${dir}/ensure-ollama-lan.sh"
  local plist="${HOME}/Library/LaunchAgents/com.opencode-qwen4.ollama.plist"
  local uid
  mkdir -p "$dir" "${HOME}/Library/LaunchAgents"
  cat > "$script" <<'EOF'
#!/bin/bash
# Re-apply Ollama's LAN bind for the menu-bar app.
# Does not set OLLAMA_CONTEXT_LENGTH. This model carries its own num_ctx.
set -u
HOST_VALUE="0.0.0.0:11434"
launchctl setenv OLLAMA_HOST "$HOST_VALUE"

serve_pid=""
for pid in $(pgrep -f '/ollama serve' 2>/dev/null || true); do
  cmd=$(ps -ww -p "$pid" -o command= 2>/dev/null || true)
  case "$cmd" in
    *"/ollama serve"*) serve_pid=$pid; break ;;
  esac
done

# 0.0.0.0 and 0.0.0.0:11434 are the same bind. A server already listening on
# every interface is left running. Restarting it to rewrite the host string
# drops the bind and makes the install fail after the quant is in place.
lan_bound=0
names=$(lsof -nP -iTCP:11434 -sTCP:LISTEN 2>/dev/null | awk 'NR > 1 { print $9 }' || true)
for name in $names; do
  case "$name" in
    "*:11434"|"0.0.0.0:11434"|"[::]:11434") lan_bound=1 ;;
  esac
done

needs_restart=0
if [[ -z "$serve_pid" || "$lan_bound" -eq 0 ]]; then
  needs_restart=1
fi

if [[ "$needs_restart" -eq 1 ]]; then
  if [[ -d /Applications/Ollama.app ]]; then
    osascript -e 'tell application "Ollama" to quit' >/dev/null 2>&1 || true
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
      if ! pgrep -f '/Applications/Ollama.app/Contents/MacOS/Ollama' >/dev/null 2>&1; then
        break
      fi
      sleep 0.5
    done
    if pgrep -f '/Applications/Ollama.app/Contents/MacOS/Ollama' >/dev/null 2>&1; then
      killall Ollama >/dev/null 2>&1 || true
      sleep 1
    fi
    open -a Ollama
  elif command -v brew >/dev/null 2>&1; then
    brew services restart ollama
  else
    echo "Start Ollama with: OLLAMA_HOST=${HOST_VALUE} ollama serve" >&2
    exit 1
  fi
fi

for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
  if lsof -nP -iTCP:11434 -sTCP:LISTEN >/dev/null 2>&1; then
    exit 0
  fi
  sleep 1
done
echo "Ollama did not open port 11434." >&2
exit 1
EOF
  chmod 755 "$script"
  cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.opencode-qwen4.ollama</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>${script}</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
EOF
  uid="$(id -u)"
  launchctl bootout "gui/${uid}/com.opencode-qwen4.ollama" >/dev/null 2>&1 || true
  launchctl bootstrap "gui/${uid}" "$plist"
  "$script"
}

write_linux_ollama_ensure() {
  if ! command -v systemctl >/dev/null 2>&1; then
    echo "No systemd. Start Ollama with: OLLAMA_HOST=${OLLAMA_BIND} ollama serve" >&2
    exit 1
  fi
  sudo mkdir -p /etc/systemd/system/ollama.service.d
  sudo tee /etc/systemd/system/ollama.service.d/opencode-qwen4.conf >/dev/null <<EOF
[Service]
Environment="OLLAMA_HOST=${OLLAMA_BIND}"
EOF
  sudo systemctl daemon-reload
  sudo systemctl enable ollama
  sudo systemctl restart ollama
}

configure_ollama_host() {
  echo "Opening Ollama on ${OLLAMA_BIND}."
  if [[ "$HW_OS" == "Darwin" ]]; then
    write_macos_ollama_ensure
  else
    write_linux_ollama_ensure
  fi
}

llama_supports_qwen4() {
  local bin="$1"
  local help=""
  [[ -x "$bin" ]] || return 1
  help="$("$bin" --help 2>&1 || true)"
  grep -q -- '--lazy-mode' <<<"$help" || return 1
  grep -q -- '--load-mode' <<<"$help" || return 1
  grep -q -- '--override-tensor' <<<"$help" || return 1
  grep -q -- '--spec-type' <<<"$help" || return 1
  grep -q 'draft-mtp' <<<"$help" || return 1
  # grep -q on a pipe fails under pipefail: strings dies with SIGPIPE (141)
  # after the first match, so a build that contains qwen4 is reported as too old.
  grep -a -q 'qwen4' "$bin" || return 1
}

build_llama() {
  local built="${LLAMA_SRC}/build/bin/llama-server"
  local jobs metal cuda arch
  if ! command -v git >/dev/null 2>&1 || ! command -v cmake >/dev/null 2>&1; then
    if [[ "$HW_OS" == "Darwin" ]] && command -v brew >/dev/null 2>&1; then
      brew install cmake git
    else
      echo "git and cmake are required to build llama.cpp." >&2
      exit 1
    fi
  fi
  mkdir -p "$(dirname "$LLAMA_SRC")"
  if [[ ! -d "${LLAMA_SRC}/.git" ]]; then
    git clone --depth 1 https://github.com/ggml-org/llama.cpp.git "$LLAMA_SRC"
  else
    git -C "$LLAMA_SRC" pull --ff-only
  fi
  arch="$(uname -m)"
  metal="OFF"
  cuda="OFF"
  if [[ "$HW_OS" == "Darwin" && "$arch" == "arm64" ]]; then
    metal="ON"
  fi
  if [[ "$HW_OS" != "Darwin" ]] && command -v nvidia-smi >/dev/null 2>&1; then
    cuda="ON"
  fi
  jobs="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)"
  echo "Building llama.cpp (Qwen4 support, Metal=${metal}, CUDA=${cuda})." >&2
  cmake -S "$LLAMA_SRC" -B "${LLAMA_SRC}/build" \
    -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_SHARED_LIBS=OFF \
    -DGGML_CUDA="$cuda" \
    -DGGML_METAL="$metal" \
    -DLLAMA_CURL=ON
  cmake --build "${LLAMA_SRC}/build" --config Release -j "$jobs" --target llama-server
  if ! llama_supports_qwen4 "$built"; then
    echo "The llama.cpp build does not advertise Qwen4 support." >&2
    exit 1
  fi
}

resolve_llama_server() {
  local candidate="${1:-}"
  local built="${LLAMA_SRC}/build/bin/llama-server"
  if [[ -n "$candidate" ]] && llama_supports_qwen4 "$candidate"; then
    printf '%s\n' "$candidate"
    return
  fi
  if [[ -x "$built" ]] && llama_supports_qwen4 "$built"; then
    printf '%s\n' "$built"
    return
  fi
  printf '\n'
}

write_llama_serve() {
  local bin="$1"
  local script="${STATE_DIR}/serve-llama.sh"
  mkdir -p "$STATE_DIR"
  cat > "$script" <<EOF
#!/bin/bash
# Serve Unsloth UD-Q4_K_XL. The engram is lazy-read from SSD.
# MoE experts that do not fit stay off the device. MTP draft depth is 2.
set -euo pipefail
args=(
  -hf ${HF_SPEC}
  --alias ${LLAMA_ALIAS}
  --host ${LLAMA_BIND}
  --port ${LLAMA_PORT}
  --ctx-size ${CONTEXT_LENGTH}
  --parallel 1
  --load-mode mmap
  --lazy-mode on
  --override-tensor per_layer_token_embd=CPU
  --spec-type draft-mtp
  --spec-draft-n-max 2
  --temp 1.0
  --top-p 0.95
  --top-k 20
  --min-p 0.0
  --reasoning on
  --reasoning-effort high
  --reasoning-format deepseek
  --jinja
)
EOF
  if [[ "$HW_KIND" == "apple" || "$HW_KIND" == "vram" ]]; then
    cat >> "$script" <<'EOF'
args+=(--flash-attn on --fit on)
EOF
  fi
  cat >> "$script" <<EOF
exec "${bin}" "\${args[@]}"
EOF
  chmod 755 "$script"
  printf '%s\n' "$script"
}

# A listening socket is not enough. llama-server binds the port while the
# quant is still downloading and answers 503 until /v1/models lists the alias.
model_alias_listed() {
  local body="$1"
  [[ -n "$body" && "$body" == *"${LLAMA_ALIAS}"* ]]
}

llama_models_ready() {
  local body=""
  body="$(curl -fsS -m 5 "http://127.0.0.1:${LLAMA_PORT}/v1/models" 2>/dev/null || true)"
  model_alias_listed "$body"
}

install_llama_service() {
  local script="$1"
  local uid log
  log="${STATE_DIR}/llama-server.log"
  : > "$log"
  if [[ "$HW_OS" == "Darwin" ]]; then
    local plist="${HOME}/Library/LaunchAgents/com.opencode-qwen4.llama.plist"
    mkdir -p "${HOME}/Library/LaunchAgents"
    cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.opencode-qwen4.llama</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>${script}</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>StandardOutPath</key>
  <string>${log}</string>
  <key>StandardErrorPath</key>
  <string>${log}</string>
</dict>
</plist>
EOF
    uid="$(id -u)"
    launchctl bootout "gui/${uid}/com.opencode-qwen4.llama" >/dev/null 2>&1 || true
    launchctl bootstrap "gui/${uid}" "$plist"
    launchctl kickstart -k "gui/${uid}/com.opencode-qwen4.llama"
  elif command -v systemctl >/dev/null 2>&1; then
    sudo tee /etc/systemd/system/opencode-qwen4-llama.service >/dev/null <<EOF
[Unit]
Description=OpenCode Qwen4 llama.cpp server
After=network.target

[Service]
ExecStart=/bin/bash ${script}
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
EOF
    sudo systemctl daemon-reload
    sudo systemctl enable --now opencode-qwen4-llama.service
  else
    echo "No launchd or systemd. The server script is ${script}" >&2
    echo "Start it in another terminal, then re-run this installer." >&2
    exit 1
  fi
  echo "llama.cpp is downloading and loading ${HF_SPEC} (about 36 GiB)."
  echo "Waiting until http://127.0.0.1:${LLAMA_PORT}/v1/models lists ${LLAMA_ALIAS}."
  echo "The server log stays quiet during the download. Cache size is the progress signal."
  echo "Log: ${log}"
  local lines=0 down=0 ticks=0 now=0 size=""
  local cache="${HOME}/.cache/huggingface/hub/models--unsloth--Qwen4-35B-A3B-GGUF"
  while true; do
    if llama_models_ready; then
      return 0
    fi
    if [[ -f "$log" ]]; then
      now="$(wc -l < "$log" | tr -d ' ')"
      if [[ "$now" -gt "$lines" ]]; then
        sed -n "$((lines + 1)),${now}p" "$log"
        lines="$now"
      fi
    fi
    if llama_service_running; then
      down=0
    else
      down=$((down + 1))
    fi
    if [[ "$down" -ge 6 ]]; then
      echo "llama-server stopped before ${LLAMA_ALIAS} was ready." >&2
      echo "See ${log}" >&2
      exit 1
    fi
    ticks=$((ticks + 1))
    if [[ "$ticks" -ge 12 ]]; then
      ticks=0
      size="missing"
      if [[ -d "$cache" ]]; then
        size="$(du -sh "$cache" 2>/dev/null | awk '{ print $1 }')"
      fi
      echo "Still loading ${LLAMA_ALIAS}. Hugging Face cache: ${size}."
    fi
    sleep 5
  done
}

llama_service_running() {
  if [[ "$HW_OS" == "Darwin" ]]; then
    local state=""
    state="$(launchctl print "gui/$(id -u)/com.opencode-qwen4.llama" 2>/dev/null || true)"
    [[ "$state" == *"state = running"* ]]
    return
  fi
  if command -v systemctl >/dev/null 2>&1; then
    if systemctl is-active --quiet opencode-qwen4-llama.service; then
      return 0
    fi
  fi
  return 1
}

discover_llama_model() {
  python3 - <<PY
import json, urllib.request
url = "http://127.0.0.1:${LLAMA_PORT}/v1/models"
prefer = "${LLAMA_ALIAS}"
with urllib.request.urlopen(url, timeout=10) as r:
    data = json.load(r)
ids = [m.get("id", "") for m in data.get("data", []) if m.get("id")]
if prefer in ids:
    print(prefer)
elif ids:
    print(ids[0])
PY
}

install_opencode() {
  export PATH="${HOME}/.opencode/bin:${PATH}"
  if command -v opencode >/dev/null 2>&1; then
    echo "OpenCode is already installed."
    return 0
  fi
  curl -fsSL https://opencode.ai/install | bash
  export PATH="${HOME}/.opencode/bin:${PATH}"
  if ! command -v opencode >/dev/null 2>&1; then
    echo "opencode is still not on PATH." >&2
    exit 1
  fi
}

write_opencode_config() {
  local base_url="$1"
  local template="$2"
  local provider="$3"
  local model_key="$4"
  if ! command -v python3 >/dev/null 2>&1; then
    echo "python3 is required to write ~/.config/opencode/opencode.json" >&2
    exit 1
  fi
  python3 - "$base_url" "$template" "$provider" "$model_key" <<'PY'
import json
import sys
from pathlib import Path

base, template_path, provider, model_key = sys.argv[1:5]
template = json.loads(Path(template_path).read_text())
template["provider"][provider]["options"]["baseURL"] = base
incoming = template["provider"][provider]
models = incoming.get("models", {})
if model_key and model_key not in models and len(models) == 1:
    only = next(iter(models.values()))
    models = {model_key: only}
    incoming["models"] = models
dest = Path.home() / ".config" / "opencode" / "opencode.json"
dest.parent.mkdir(parents=True, exist_ok=True)
current = {}
if dest.exists():
    try:
        current = json.loads(dest.read_text())
    except json.JSONDecodeError:
        current = {}
if not isinstance(current, dict):
    current = {}
current["$schema"] = template["$schema"]
if model_key:
    current["model"] = provider + "/" + model_key
else:
    current["model"] = template["model"]
current.setdefault("permission", template["permission"])
current.setdefault("provider", {})
existing = current["provider"].get(provider, {})
merged_models = {}
if isinstance(existing, dict):
    merged_models.update(existing.get("models", {}))
merged_models.update(incoming.get("models", {}))
incoming["models"] = merged_models
current["provider"][provider] = incoming
dest.write_text(json.dumps(current, indent=2) + "\n")
print(dest)
PY
}

write_runtime_env() {
  local runtime="$1"
  local model_id="$2"
  local base_url="$3"
  mkdir -p "$STATE_DIR"
  cat > "${STATE_DIR}/runtime.env" <<EOF
RUNTIME=${runtime}
MODEL_ID=${model_id}
BASE_URL=${base_url}
EOF
  echo "Wrote ${STATE_DIR}/runtime.env"
}

link_skills() {
  local root dest
  for root in \
    "${HOME}/.claude/skills" \
    "${HOME}/.grok/skills" \
    "${HOME}/.codex/skills"
  do
    dest="${root}/opencode-qwen4"
    mkdir -p "$root"
    if [[ -e "$dest" && ! -L "$dest" ]]; then
      echo "leave existing ${dest} (not a symlink)"
      continue
    fi
    ln -sfn "$SKILL_DIR" "$dest"
    echo "linked ${dest}"
  done
}

print_lan_ips() {
  local iface ip
  if command -v ipconfig >/dev/null 2>&1; then
    for iface in en0 en1 en2 en3; do
      ip="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
      if [[ -n "$ip" ]]; then
        echo "$ip"
      fi
    done
    return 0
  fi
  if command -v ip >/dev/null 2>&1; then
    ip -4 -o addr show scope global 2>/dev/null | awk '{ print $4 }' | cut -d/ -f1
    return 0
  fi
  ifconfig 2>/dev/null | awk '/inet / && $2 != "127.0.0.1" { print $2 }'
}

listening_on() {
  local port="$1" name="" names=""
  names="$(lsof -nP -iTCP:"${port}" -sTCP:LISTEN 2>/dev/null | awk 'NR > 1 { print $9 }' || true)"
  for name in $names; do
    if is_lan_listen_name "$name" "$port"; then
      return 0
    fi
  done
  return 1
}

print_host_summary() {
  local ip port base
  echo
  echo "Quant: ${HF_SPEC}"
  if [[ "$RUNTIME" == "ollama" ]]; then
    port=11434
    base="http://127.0.0.1:11434/v1"
    echo "Runtime: Ollama"
    echo "Ollama model: ${OLLAMA_TAG}"
    echo "OpenCode model: ${OLLAMA_MODEL_ID}"
  else
    port="$LLAMA_PORT"
    base="http://127.0.0.1:${LLAMA_PORT}/v1"
    echo "Runtime: llama.cpp"
    echo "OpenCode model: ${LLAMA_MODEL_ID}"
    if ! llama_models_ready; then
      echo "llama.cpp is not serving ${LLAMA_ALIAS} yet." >&2
      exit 1
    fi
  fi
  echo "This computer: ${base}"
  if listening_on "$port"; then
    echo "LAN addresses:"
    while IFS= read -r ip; do
      [[ -n "$ip" ]] || continue
      echo "  http://${ip}:${port}/v1"
    done <<EOF
$(print_lan_ips)
EOF
  else
    echo "The server is not listening on the LAN yet." >&2
    exit 1
  fi
}

mode="check"
assume_yes=0
allow_slow=0
link_only=0
force_llama=0
force_ollama=0
client_url=""
client_base=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install) mode="install"; shift ;;
    --yes) assume_yes=1; shift ;;
    --allow-slow) allow_slow=1; shift ;;
    --link) link_only=1; shift ;;
    --llama-cpp) force_llama=1; shift ;;
    --ollama) force_ollama=1; shift ;;
    --client)
      if [[ $# -lt 2 ]]; then
        echo "--client needs a host URL" >&2
        exit 2
      fi
      client_url="$2"
      shift 2
      ;;
    --self-test) mode="self-test"; shift ;;
    -h|--help) mode="help"; shift ;;
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ "$mode" == "check" && "$link_only" -eq 1 ]]; then
  mode="link"
fi

case "$mode" in
  help)
    usage
    exit 0
    ;;
  self-test)
    self_test
    exit 0
    ;;
  link)
    link_skills
    exit 0
    ;;
esac

detect_hardware
evaluate_numbers "$HW_KIND" "$HW_MEM_MIB" "$HW_RAM_MIB" "$HW_DISK_MIB" "$HW_MODEL_PRESENT"

if [[ -n "$client_url" ]]; then
  client_base="$(normalize_base "$client_url")"
  if [[ "$force_llama" -eq 1 ]]; then
    RUNTIME="llama"
    RUNTIME_NOTE="Client pointed at llama.cpp."
  elif [[ "$force_ollama" -eq 1 ]]; then
    RUNTIME="ollama"
    RUNTIME_NOTE="Client pointed at Ollama."
  else
    RUNTIME="$(probe_client_runtime "$client_base")"
    RUNTIME_NOTE="Client mode does not load the model on this computer."
  fi
else
  choose_runtime
fi

print_report

if [[ -n "$client_url" ]]; then
  echo
  echo "Client mode does not load the model on this computer."
  echo "OpenCode will use ${client_base}"
  echo "OpenCode model: $(model_id_for_runtime "$RUNTIME")"
  if [[ "$VERDICT" != "CAN" && "$VERDICT" != "SLOW" ]]; then
    echo "This computer cannot host the model. A client install does not need it to."
  fi
fi

if [[ "$mode" == "check" ]]; then
  if [[ -n "$client_url" ]]; then
    echo
    echo "Nothing was changed."
    echo "Install the client with: ${INVOKED} --client ${client_url} --install"
    exit 0
  fi
  next_step_host
  case "$VERDICT" in
    CAN) exit 0 ;;
    SLOW) exit 3 ;;
    *) exit 1 ;;
  esac
fi

# --install
if [[ -n "$client_url" ]]; then
  model_key="${OLLAMA_TAG}"
  template="$OLLAMA_TEMPLATE"
  provider="ollama"
  if [[ "$RUNTIME" == "llama" ]]; then
    model_key="$LLAMA_ALIAS"
    template="$LLAMA_TEMPLATE"
    provider="llamacpp"
  fi
  echo
  echo "This will install OpenCode, point it at ${client_base}, and link the skill."
  echo "It will not pull the model or bind a server."
  echo
  confirm_install
  install_opencode
  write_opencode_config "$client_base" "$template" "$provider" "$model_key"
  write_runtime_env "$RUNTIME" "${provider}/${model_key}" "$client_base"
  link_skills
  echo
  echo "Client config written. Model endpoint: ${client_base}"
  echo "OpenCode model: ${provider}/${model_key}"
  exit 0
fi

host_install_allowed
print_lan_warning
echo
confirm_install

if [[ "$RUNTIME" == "ollama" ]]; then
  require_command_or_install_ollama
  configure_ollama_host
  if ! create_ollama_model; then
    echo "Serving the quant with llama.cpp on port ${LLAMA_PORT} instead." >&2
    RUNTIME="llama"
    RUNTIME_NOTE="Ollama could not pull the split GGUF, so llama.cpp will serve it."
  fi
fi

if [[ "$RUNTIME" == "ollama" ]]; then
  install_opencode
  write_opencode_config "http://127.0.0.1:11434/v1" "$OLLAMA_TEMPLATE" "ollama" "$OLLAMA_TAG"
  write_runtime_env "ollama" "$OLLAMA_MODEL_ID" "http://127.0.0.1:11434/v1"
else
  llama_bin="$(resolve_llama_server "$(command -v llama-server 2>/dev/null || true)")"
  if [[ -z "$llama_bin" ]]; then
    build_llama
    llama_bin="${LLAMA_SRC}/build/bin/llama-server"
  fi
  serve_script="$(write_llama_serve "$llama_bin")"
  install_llama_service "$serve_script"
  llama_key="$(discover_llama_model || true)"
  if [[ -z "$llama_key" ]]; then
    llama_key="$LLAMA_ALIAS"
  fi
  LLAMA_MODEL_ID="llamacpp/${llama_key}"
  install_opencode
  write_opencode_config "http://127.0.0.1:${LLAMA_PORT}/v1" "$LLAMA_TEMPLATE" "llamacpp" "$llama_key"
  write_runtime_env "llama" "$LLAMA_MODEL_ID" "http://127.0.0.1:${LLAMA_PORT}/v1"
fi

link_skills
print_host_summary
