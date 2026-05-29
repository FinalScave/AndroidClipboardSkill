#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
skill_root="$(cd "$script_dir/.." && pwd)"
dex_file="$skill_root/bin/set-android-clipboard.dex"
device_dex="/data/local/tmp/android-clipboard-skill-setclip.dex"
serial=""
label="AndroidClipboardSkill"
read_stdin=false
keep_device_dex=false
adb_path="${ADB:-}"

usage() {
  cat <<'EOF'
Usage:
  set_android_clipboard.sh [options] "text"
  set_android_clipboard.sh [options] --stdin < text.txt

Options:
  --device SERIAL       Target a specific adb device.
  --adb PATH            Use a specific adb executable.
  --label LABEL         Clipboard label. Default: AndroidClipboardSkill.
  --stdin               Read clipboard text from stdin.
  --keep-device-dex     Do not remove the helper dex from /data/local/tmp.
  -h, --help            Show this help.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --device)
      serial="${2:-}"
      if [[ -z "$serial" ]]; then
        echo "--device requires a serial" >&2
        exit 1
      fi
      shift 2
      ;;
    --adb)
      adb_path="${2:-}"
      if [[ -z "$adb_path" ]]; then
        echo "--adb requires a path" >&2
        exit 1
      fi
      shift 2
      ;;
    --label)
      label="${2:-}"
      if [[ -z "$label" ]]; then
        echo "--label requires a value" >&2
        exit 1
      fi
      shift 2
      ;;
    --stdin)
      read_stdin=true
      shift
      ;;
    --keep-device-dex)
      keep_device_dex=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      break
      ;;
  esac
done

resolve_adb() {
  if [[ -n "$adb_path" ]]; then
    if [[ -x "$adb_path" ]]; then
      printf '%s\n' "$adb_path"
      return
    fi
    echo "ADB path is not executable: $adb_path" >&2
    exit 1
  fi

  if command -v adb >/dev/null 2>&1; then
    command -v adb
    return
  fi

  local candidates=()
  [[ -n "${ANDROID_HOME:-}" ]] && candidates+=("$ANDROID_HOME/platform-tools/adb")
  [[ -n "${ANDROID_SDK_ROOT:-}" ]] && candidates+=("$ANDROID_SDK_ROOT/platform-tools/adb")
  candidates+=(
    "$HOME/Library/Android/sdk/platform-tools/adb"
    "$HOME/Android/Sdk/platform-tools/adb"
    "/opt/homebrew/bin/adb"
    "/usr/local/bin/adb"
  )

  local candidate
  for candidate in "${candidates[@]}"; do
    if [[ -x "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return
    fi
  done

  echo "adb was not found. Pass --adb PATH or set ADB, ANDROID_HOME, or ANDROID_SDK_ROOT." >&2
  exit 1
}

adb_bin="$(resolve_adb)"

if [[ "$read_stdin" == true ]]; then
  text="$(cat)"
elif [[ $# -gt 0 ]]; then
  text="$*"
else
  if [[ -t 0 ]]; then
    echo "No clipboard text provided" >&2
    usage >&2
    exit 1
  fi
  text="$(cat)"
fi

if [[ ! -f "$dex_file" ]]; then
  echo "Helper dex was not found: $dex_file" >&2
  echo "Rebuild it with scripts/build_helper_dex.sh on a host with Android SDK build tools." >&2
  exit 1
fi

adb_cmd=("$adb_bin")
if [[ -n "$serial" ]]; then
  adb_cmd+=(-s "$serial")
else
  devices=()
  while IFS= read -r device; do
    devices+=("$device")
  done < <("${adb_cmd[@]}" devices | awk 'NR > 1 && $2 == "device" {print $1}')
  if [[ "${#devices[@]}" -eq 0 ]]; then
    echo "No connected adb device is available" >&2
    exit 1
  fi
  if [[ "${#devices[@]}" -gt 1 ]]; then
    echo "Multiple adb devices are connected. Pass --device SERIAL." >&2
    "${adb_cmd[@]}" devices >&2
    exit 1
  fi
fi

encode_base64() {
  base64 | tr -d '\n'
}

text_b64="$(printf '%s' "$text" | encode_base64)"
label_b64="$(printf '%s' "$label" | encode_base64)"

"${adb_cmd[@]}" push "$dex_file" "$device_dex" >/dev/null

cleanup_device() {
  if [[ "$keep_device_dex" != true ]]; then
    "${adb_cmd[@]}" shell rm -f "$device_dex" >/dev/null 2>&1 || true
  fi
}
trap cleanup_device EXIT

"${adb_cmd[@]}" shell CLASSPATH="$device_dex" app_process /system/bin \
  com.agenttools.androidclipboard.SetAndroidClipboard "$text_b64" "$label_b64" >/dev/null

echo "Android clipboard updated"
