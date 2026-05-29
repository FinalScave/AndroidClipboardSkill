#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
skill_root="$(cd "$script_dir/.." && pwd)"
repo_root="$(cd "$skill_root/.." && pwd)"
source_file="$repo_root/src/main/java/com/agenttools/androidclipboard/SetAndroidClipboard.java"
output_file="$skill_root/bin/set-android-clipboard.dex"
build_dir="${TMPDIR:-/tmp}/android-clipboard-skill-build.$$"

cleanup() {
  rm -rf "$build_dir"
}
trap cleanup EXIT

find_android_jar() {
  local sdk_roots=()
  [[ -n "${ANDROID_HOME:-}" ]] && sdk_roots+=("$ANDROID_HOME")
  [[ -n "${ANDROID_SDK_ROOT:-}" ]] && sdk_roots+=("$ANDROID_SDK_ROOT")
  sdk_roots+=("$HOME/Library/Android/sdk")

  local best_api=-1
  local best_jar=""
  local root platform api jar
  for root in "${sdk_roots[@]}"; do
    [[ -d "$root/platforms" ]] || continue
    for platform in "$root"/platforms/android-*; do
      [[ -d "$platform" ]] || continue
      api="${platform##*/android-}"
      jar="$platform/android.jar"
      if [[ "$api" =~ ^[0-9]+$ && -f "$jar" && "$api" -gt "$best_api" ]]; then
        best_api="$api"
        best_jar="$jar"
      fi
    done
  done
  printf '%s\n' "$best_jar"
}

find_d8() {
  if command -v d8 >/dev/null 2>&1; then
    command -v d8
    return
  fi
  if [[ -n "${ANDROID_HOME:-}" && -d "${ANDROID_HOME}/build-tools" ]]; then
    find "${ANDROID_HOME}/build-tools" -name d8 | sort | tail -1
    return
  fi
  if [[ -n "${ANDROID_SDK_ROOT:-}" && -d "${ANDROID_SDK_ROOT}/build-tools" ]]; then
    find "${ANDROID_SDK_ROOT}/build-tools" -name d8 | sort | tail -1
    return
  fi
  find "$HOME/Library/Android/sdk/build-tools" -name d8 2>/dev/null | sort | tail -1
}

android_jar="$(find_android_jar)"
d8_bin="$(find_d8)"

if [[ -z "$android_jar" ]]; then
  echo "Android SDK android.jar was not found. Set ANDROID_HOME or ANDROID_SDK_ROOT." >&2
  exit 1
fi

if [[ -z "$d8_bin" ]]; then
  echo "Android SDK d8 was not found. Set ANDROID_HOME or ANDROID_SDK_ROOT." >&2
  exit 1
fi

mkdir -p "$build_dir/classes" "$build_dir/dex" "$(dirname "$output_file")"
javac -cp "$android_jar" -source 8 -target 8 -d "$build_dir/classes" "$source_file"
"$d8_bin" --min-api 26 --output "$build_dir/dex" "$build_dir/classes/com/agenttools/androidclipboard/SetAndroidClipboard.class"
cp "$build_dir/dex/classes.dex" "$output_file"
echo "$output_file"
