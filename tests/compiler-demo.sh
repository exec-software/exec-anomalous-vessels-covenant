#!/usr/bin/env bash
# Copyright (C) 2008 - 2026 Execute Software. All rights reserved.
# SPDX-License-Identifier: MIT
# Optional two-component test. Use two trusted Linux SDKs that differ in
# nilcompiler and have byte-identical nilinterpreter executables.
set -euo pipefail
umask 077
export LC_ALL=C
root=$(cd "$(dirname "$0")/.." && pwd -P)
cli=${COVENANT_CLI:-"$root/covenant"}
fail() { echo "compiler-demo: $*" >&2; exit 1; }
[[ $# == 2 ]] || fail "usage: $0 ORIGINAL_SDK UPDATED_SDK"
[[ -x $cli ]] || fail "set COVENANT_CLI to the Covenant executable"
old=$(cd -- "$1" && pwd -P)
new=$(cd -- "$2" && pwd -P)
for sdk in "$old" "$new"; do
    for tool in nilcompiler nilinterpreter; do
        [[ -f $sdk/$tool && -x $sdk/$tool ]] || fail "missing $tool in $sdk"
    done
done
cmp -s "$old/nilinterpreter" "$new/nilinterpreter" || fail "the interpreters must be identical"

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
work=$(cd "$work" && pwd -P)
compiler=exec-nilf-compiler
interpreter=exec-nilf-interpreter
digest() { sha256sum < "$1" | cut -d' ' -f1; }
before=$(digest "$old/nilcompiler")
after=$(digest "$new/nilcompiler")
runtime=$(digest "$old/nilinterpreter")
[[ $before != "$after" ]] || fail "the compiler must change"

# This check runs inside the provider's isolated candidate environment.
# It cannot import the source SDK or pick a fallback tool from PATH.
cat > "$work/health" <<'HEALTH'
#!/bin/sh
set -eu
cd /tmp
cat > proof.ny <<'NY'
module covenant.proof
fn square(value: i32) -> i32
    return value * value
end fn

fn main() -> i32
    if square(12) != 144 then panic("unexpected arithmetic result") end if
    println("Covenant compiler proof passed")
    return 0
end fn
NY
/units/exec-nilf-compiler -q --no-stdlib --no-bundle -o proof.nil proof.ny
result=$(/units/exec-nilf-interpreter --no-ai --strict-bounds --memory-mode=safe proof.nil)
[ "$result" = 'Covenant compiler proof passed' ]
HEALTH
chmod 700 "$work/health"

# Test signing material never leaves the temporary fixture.
openssl genpkey -algorithm ED25519 -out "$work/key.pem"
openssl pkey -in "$work/key.pem" -pubout -out "$work/public.pem"
release() {
    local dir=$1 sequence=$2 sdk=$3 hash=$4
    mkdir -p "$dir/objects"
    cp -- "$sdk/nilcompiler" "$dir/objects/$hash"
    if [[ $sequence == 1 ]]; then
        cp -- "$sdk/nilinterpreter" "$dir/objects/$runtime"
    fi
    {
        printf 'covenant-1 nilf stable linux-x86-64 %s\n' "$sequence"
        printf '%s v%s nil1 %s %s %s@nil1\n' "$compiler" "$sequence" \
            "$(stat -c %s "$dir/objects/$hash")" "$hash" "$interpreter"
        printf '%s v1 nil1 %s %s -\n' "$interpreter" "$(stat -Lc %s "$old/nilinterpreter")" "$runtime"
    } > "$dir/manifest"
    openssl pkeyutl -sign -rawin -inkey "$work/key.pem" -in "$dir/manifest" -out "$dir/manifest.sig"
}

run() { "$cli" "$work/store" "$@"; }
plan() {
    local ticket
    ticket=$(run "$@" | awk '$1 == "plan" && NF == 2 {print $2}') || fail "$1 failed"
    [[ $ticket =~ ^[0-9a-f]{64}$ ]] || fail "expected one plan digest for $1"
    printf '%s\n' "$ticket"
}
verify() {
    local sdk=$1 current driver
    run resolve "$compiler" "$interpreter" > "$work/selected"
    { read -r current; read -r driver; } < "$work/selected"
    [[ ${current%/*} == "${driver%/*}" ]] || fail "mixed generations"
    [[ $current == /* && $driver == /* ]] || fail "expected absolute unit paths"
    cmp -- "$current" "$sdk/nilcompiler"
    cmp -- "$driver" "$old/nilinterpreter"
}

release "$work/first" 1 "$old" "$before"
release "$work/second" 2 "$new" "$after"
[[ ! -e $work/second/objects/$runtime ]] || fail "second release included an interpreter"
run init nilf stable linux-x86-64 "$work/public.pem" "$work/health"
initial=$(plan check "$work/first")
run apply "$work/first" "$initial"
verify "$old"
update=$(plan check "$work/second")
verify "$old"
run apply "$work/second" "$update"
verify "$new"
echo 'Updated the compiler from a one-object release and retained the interpreter'
restore=$(plan rollback)
verify "$new"
run rollback "$restore"
verify "$old"
echo 'Restored the original compiler and verified the interpreter again'
