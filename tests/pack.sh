#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
# Run after building release.nil and the plan rite.
set -euo pipefail
umask 077
export LC_ALL=C
root=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
pack=$root/scripts/pack.sh
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
key=$PWD/publisher.pem
openssl genpkey -algorithm ED25519 -out "$key"
openssl pkey -in "$key" -pubout -out public.pem
openssl genpkey -algorithm ED25519 -out other.pem
one="$PWD/release one"
two="$PWD/release two"
mkdir initial changed
printf 'covenant-1 tools stable linux-x86-64 1\ncompiler v1 cli runtime@vm\nruntime v1 vm -\n' >initial/recipe
printf 'first\0compiler' >initial/compiler
printf 'runtime\0bytes' >initial/runtime
hash() { sha256sum <"$1" | cut -c1-64; }
check() {
    local dir=$1 count=$2
    openssl pkeyutl -verify -rawin -pubin -inkey public.pem -in "$dir/manifest" -sigfile "$dir/manifest.sig" >/dev/null
    [[ $(find "$dir/objects" -mindepth 1 -maxdepth 1 -type f -printf x | wc -c) == "$count" ]]
    [[ $(find "$dir" -mindepth 1 -maxdepth 1 -printf x | wc -c) == 3 ]]
}
bad() {
    local label=$1 input=$2 signer=$3
    shift 3
    if "$pack" "$input" refused "$signer" "$@" >result 2>&1; then
        echo "Unexpectedly published $label" >&2
        exit 1
    fi
    [[ ! -e refused && ! -L refused ]]
}
"$pack" initial "$one" "$key" >/dev/null
check "$one" 2
cmp initial/compiler "$one/objects/$(hash initial/compiler)"
cmp initial/runtime "$one/objects/$(hash initial/runtime)"
sed '1s/ 1$/ 2/;s/compiler v1/compiler v2/' initial/recipe >changed/recipe
printf 'second\0compiler' >changed/compiler
"$pack" changed "$two" "$key" "$one" >plan
grep -Fxq 'keep runtime v1' plan
check "$two" 1
cmp changed/compiler "$two/objects/$(hash changed/compiler)"
[[ ! -e "$two/objects/$(hash initial/runtime)" ]]
diff -u <(tail -1 "$one/manifest") <(tail -1 "$two/manifest")
cp initial/runtime changed/runtime
"$pack" changed repeated "$key" "$one" >/dev/null
diff -r "$two" repeated
printf 'changed' >>changed/runtime
bad 'undeclared object change' changed "$key" "$one"
mv changed/runtime saved
bad 'no base for missing files' changed "$key"
bad 'different publisher' changed other.pem "$one"
bad 'stale sequence' initial "$key" "$one"
mv changed/compiler backup
bad 'missing new object' changed "$key" "$one"
ln -s "$PWD/backup" changed/compiler
bad 'linked component' changed "$key" "$one"
unlink changed/compiler
cp backup changed/compiler
ln -s "$PWD/missing" changed/runtime
bad 'dangling inherited input' changed "$key" "$one"
unlink changed/runtime
cp "$key" changed/compiler
bad 'copied private key' changed "$key" "$one"
cp backup changed/compiler
cp -R "$one" damaged
printf '\n' >>damaged/manifest
bad 'invalid signed base' changed "$key" damaged
cp initial/recipe changed/recipe
sed -i '1s/ 1$/ 2/' changed/recipe
bad 'same release changed bytes' changed "$key" "$one"
sed -i 's/compiler v1/compiler v2/;s/runtime@vm/runtime@other/' changed/recipe
bad 'different ABI' changed "$key" "$one"
sed -i 's/runtime@other/runtime@vm/;s/^compiler /..\/compiler /' changed/recipe
bad 'path in component name' changed "$key" "$one"
if "$pack" initial "$two" "$key" >/dev/null 2>&1; then exit 1; fi
diff -r "$two" repeated
# A new component with bytes already available in the base needs no transfer.
printf 'covenant-1 tools stable linux-x86-64 2\ncompiler v2 cli runtime@vm\nruntime v1 vm -\n' >changed/recipe
cp initial/runtime changed/compiler
"$pack" changed shared "$key" "$one" >/dev/null
check shared 0
[[ -z $(find . -maxdepth 1 -name '.pack.*' -print -quit) ]]
echo 'Published authenticated full and incremental releases, verified retained and shared bytes, refused invalid publication'
