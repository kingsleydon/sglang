#!/bin/sh
# verify_recurrent_state.sh IMAGE: prove IMAGE is the live image plus the two patched files.
#   1. its layers are the live layers plus two, and its config differs only in labels;
#   2. every other file in the root filesystem has the same type, size, mode, owner, mtime and link target;
#   3. every other file under /sgl-workspace/sglang has the same SHA-256.
set -eu
LIVE=ghcr.io/kingsleydon/sglang-qwen4:phala-qwen4-lora-3@sha256:fc41fcb74f867a49f9556936fa4ddeede171b60b6dd534fd3c4992a7109a6b3e
IMAGE=$1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '%s\n' /sgl-workspace/sglang/python/sglang/srt/managers/schedule_batch.py \
  /sgl-workspace/sglang/python/sglang/srt/managers/scheduler_components/batch_result_processor.py > "$T/expected"

inspect() { docker image inspect --format "$2" "$1"; }
inspect "$LIVE" '{{range .RootFS.Layers}}{{println .}}{{end}}' | sed '/^$/d' > "$T/live.layers"
inspect "$IMAGE" '{{range .RootFS.Layers}}{{println .}}{{end}}' | sed '/^$/d' > "$T/new.layers"
n=$(wc -l < "$T/live.layers")
head -n "$n" "$T/new.layers" | cmp - "$T/live.layers"
test "$(wc -l < "$T/new.layers")" -eq $((n + 2))

for i in "$LIVE" "$IMAGE"; do
  inspect "$i" '{{json .Config.Env}} {{json .Config.Entrypoint}} {{json .Config.Cmd}} {{json .Config.User}} {{.Config.WorkingDir}} {{json .Config.ExposedPorts}} {{json .Config.Volumes}} {{json .Config.StopSignal}} {{json .Config.Shell}} {{json .Config.Healthcheck}}'
done | uniq | wc -l | grep -qx 1

# Docker writes the excluded files itself. Directory mtimes are left out:
# replacing a file touches its parent. Sorting runs here, as sort leaves temp files.
list='find / -xdev \( -path /proc -o -path /sys -o -path /dev -o -path /.dockerenv -o -path /etc/mtab -o -path /etc/hosts -o -path /etc/hostname -o -path /etc/resolv.conf \) -prune -o \
  \( -type d -printf "%p\t%y %m %U:%G\n" -o -printf "%p\t%y %m %U:%G %s %T@ %l\n" \)'
hash='cd /sgl-workspace/sglang && find "$PWD" -type f -print0 | xargs -0 -P8 -n200 sha256sum | sed -E "s/^([0-9a-f]+)  (.*)/\2\t\1/"'
for part in list hash; do
  eval "cmd=\$$part"
  for side in live new; do
    [ $side = live ] && i=$LIVE || i=$IMAGE
    docker run --rm --network none --entrypoint sh "$i" -c "$cmd" | LC_ALL=C sort > "$T/$side.$part" &
  done
  wait
  test "$(wc -l < "$T/live.$part")" -gt 1000
  # A failed listing shows up as missing lines, and so as a difference.
  diff "$T/live.$part" "$T/new.$part" | sed -n 's/^[<>] //p' | cut -f1 | LC_ALL=C sort -u > "$T/changed"
  diff "$T/expected" "$T/changed" || { echo "FAIL: unexpected changes ($part)" >&2; exit 1; }
  echo "$part: $(wc -l < "$T/live.$part") entries, only the 2 patched files differ"
done
echo "VERIFIED: $IMAGE is the live image plus the recurrent-state fix"
