#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
set -euo pipefail
umask 077
export LC_ALL=C
unset COVENANT_MANAGER
root=$(cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
store="$work/managed service"
cli=$root/covenant
vessel=exec-anomalous-vessels-covenant
rite=exec-anomalous-rite-covenant-plan
worker=$root/build/covenant.nil
# Fixture release sequences start at 1. Give each replacement a distinct
# package version even when the installed worker has already rolled to v2.
installed=$(<"$root/version")
[[ $installed =~ ^v([1-9][0-9]*)$ ]]
first_version=${BASH_REMATCH[1]}
planner=${COVENANT_PLAN:-$root/build/covenant-plan.nil}
sha() { sha256sum < "$1" | cut -d' ' -f1; }
command_for() { "$cli" "$store" "$@"; }
ticket() { command_for "$@" | awk '$1=="plan" && NF==2 {print $2}'; }
field() { command_for status | awk -v key="$1" '$1==key {print $2}'; }
refuse() {
    local old
    old=$(sha "$store/head")
    if command_for "$@" >"$work/out" 2>"$work/error"; then echo "unexpected success: $1" >&2; exit 1; fi
    [[ $(sha "$store/head") == "$old" && -s $work/error ]]
}
openssl genpkey -algorithm ED25519 -out "$work/key"
openssl pkey -in "$work/key" -pubout -out "$work/pub"
cat > "$work/health" <<'HEALTH'
#!/bin/sh
set -eu
test -s /units/exec-anomalous-rite-covenant-plan
test -s /units/exec-anomalous-vessels-covenant
test ! -e /head
test ! -e /home
HEALTH
chmod 700 "$work/health"
command_for init covenant stable linux-x86-64 "$work/pub" "$work/health"
release() {
    local n=$1 code=$2 out=$work/r$1
    mkdir -p "$out/objects"
    cp "$code" "$out/objects/$(sha "$code")"
    {
        printf 'covenant-1 covenant stable linux-x86-64 %s\n' "$n"
        printf '%s v1-rc.1 ny1 %s %s -\n' "$rite" "$(stat -c %s "$planner")" "$(sha "$planner")"
        printf '%s v%s ny1 %s %s %s@ny1\n' "$vessel" "$((first_version + n - 1))" "$(stat -c %s "$code")" "$(sha "$code")" "$rite"
    } > "$out/manifest"
    openssl pkeyutl -sign -rawin -inkey "$work/key" -in "$out/manifest" -out "$out/manifest.sig"
}
"$root/scripts/pack-manager.sh" "$work/r1" "$work/key" 1 > "$work/package"
command_for apply "$work/r1" "$(ticket check "$work/r1")" > "$work/activate"
grep -Fxq "managed-review $(field active)" "$work/activate"
first=$(field active)
command_for resolve "$vessel" "$rite" > "$work/original"
# Each line carries the same generation. Never emit a partial result.
refuse resolve "$vessel" absent
[[ ! -s $work/out ]]
# A correctly signed but nonfunctional replacement cannot disable its own recovery.
printf 'broken worker' > "$work/bad"
release 2 "$work/bad"
approval=$(ticket check "$work/r2")
[[ $approval =~ ^[0-9a-f]{64}$ ]]
refuse apply "$work/r2" "$approval"
[[ $(field active) == "$first" ]]
for n in 3 4; do
    # Compile a separately identifiable compatible build. The selector
    # format and preview digest remain the same across both upgrades.
    sed "s/unknown selector request/unknown selector request in test build $n/" "$root/code/main.ny" > "$work/revision.ny"
    "$NIL_SDK/nilcompiler" -q --no-bundle -I "$NIL_SDK" -o "$work/worker-$n" "$work/revision.ny"
    release "$n" "$work/worker-$n"
    before=$(field active)
    command_for apply "$work/r$n" "$(ticket check "$work/r$n")" > "$work/activate"
    grep -Fxq "managed-review $before" "$work/activate"
    grep -Fxq "managed-review $(field active)" "$work/activate"
    [[ $(find "$work/r$n/objects" -type f | wc -l) == 1 ]]
done
cmp "$(head -1 "$work/original")" "$worker"
echo 'Covenant updated its own managed worker twice and kept the original execution paths readable'
# The active managed pair must also review changes to other environments.
printf 'hello' > "$work/payload"
mkdir -p "$work/other/objects"
cp "$work/payload" "$work/other/objects/$(sha "$work/payload")"
printf 'covenant-1 sample stable linux-x86-64 1\nexample v1 data 5 %s -\n' "$(sha "$work/payload")" > "$work/other/manifest"
openssl pkeyutl -sign -rawin -inkey "$work/key" -in "$work/other/manifest" -out "$work/other/manifest.sig"
"$cli" "$work/app" init sample stable linux-x86-64 "$work/pub" /usr/bin/true
approval=$("$cli" "$work/app" check "$work/other" | awk '$1=="plan" && NF==2 {print $2}')
COVENANT_MANAGER="$store" "$cli" "$work/app" apply "$work/other" "$approval" > "$work/other-activation"
grep -Fxq "managed-review $(field active)" "$work/other-activation"
# Exercise loss of both the current worker and the immediate fallback.
for n in 3 4; do
    file=$store/objects/$(sha "$work/worker-$n")
    chmod 700 "$file"
    echo damaged > "$file"
    chmod 500 "$file"
done
refuse check
refuse rollback
refuse rollback --to "$(sha "$work/payload")"
approval=$(ticket rollback --to "$first")
command_for rollback --to "$first" "$approval" > "$work/restore"
[[ $(field generation) == 4 && $(field highest) == 4 && $(field previous) == - ]]
command_for resolve "$vessel" "$rite" > "$work/restored"
cmp "$work/restored" "$work/original"
refuse check "$work/r3"
command_for check >/dev/null
echo 'The independent bootstrap skipped two damaged worker builds and restored the known-good pair'
