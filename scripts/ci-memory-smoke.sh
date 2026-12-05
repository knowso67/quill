#!/usr/bin/env bash
# Linux memory smoke (docs/decisions/ci-memory-check.md): open the real UI
# window of a demo-capture build on a virtual X display with software Vulkan
# (Mesa lavapipe), wait for its ready marker, let it idle, and sample the
# process resident set, failing above MEMORY_MAX_RSS_MB.
# Usage: ci-memory-smoke.sh <quill-binary> <out-dir> [kind]
set -euo pipefail

bin=${1:?usage: ci-memory-smoke.sh <quill-binary> <out-dir> [kind]}
out=${2:?usage: ci-memory-smoke.sh <quill-binary> <out-dir> [kind]}
shift 2
kind=${1:-ready-chats}

mkdir -p "$out"
out=$(cd "$out" && pwd)
bin=$(cd "$(dirname "$bin")" && pwd)/$(basename "$bin")
here=$(cd "$(dirname "$0")" && pwd)

icd=${VK_ICD_FILENAMES:-}
if [ -z "$icd" ]; then
  for f in /usr/share/vulkan/icd.d/lvp_icd*.json; do
    if [ -f "$f" ]; then icd=$f; break; fi
  done
fi
[ -n "$icd" ] || { echo "no lavapipe ICD found (install mesa-vulkan-drivers)" >&2; exit 1; }
export VK_ICD_FILENAMES=$icd

display=:98
Xvfb "$display" -screen 0 1280x800x24 >"$out/xvfb.log" 2>&1 &
xvfb=$!
app=
cleanup() {
  if [ -n "$app" ]; then kill "$app" 2>/dev/null || true; fi
  kill "$xvfb" 2>/dev/null || true
}
trap cleanup EXIT
for _ in $(seq 1 50); do
  [ -S "/tmp/.X11-unix/X${display#:}" ] && break
  sleep 0.2
done

limit=${MEMORY_MAX_RSS_MB:-}

rm -f "$out/.quill-ready-$kind"
env DISPLAY="$display" QUILL_DEMO_LINGER_MS=30000 QUILL_REDUCED_MOTION=1 \
  QUILL_DEMO_WINDOW_SIZE=1200x740 \
  "$bin" --screenshot-demo "$kind" "$out" >"$out/$kind.log" 2>&1 &
app=$!
ready=0
for _ in $(seq 1 180); do
  if [ -f "$out/.quill-ready-$kind" ]; then ready=1; break; fi
  kill -0 "$app" 2>/dev/null || break
  sleep 1
done

failed=0
if [ "$ready" = 1 ]; then
  sleep 2
  limit_args=()
  [ -n "$limit" ] && limit_args=(--max-rss-mb "$limit")
  if ! python3 -I "$here/ci-memory-check.py" "$app" --seconds 10 "${limit_args[@]}" \
    | tee "$out/memory.txt"; then
    failed=1
  fi
else
  echo "FAIL $kind: window never became ready"
  failed=1
fi

status=0
wait "$app" || status=$?
app=
tail -n 20 "$out/$kind.log" || true
[ "$failed" = 0 ] || exit 1
echo "ok $kind"
