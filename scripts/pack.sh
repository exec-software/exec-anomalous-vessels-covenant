#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
# Offline publisher. Supply a dedicated private recipe directory and a
# separate Ed25519 signing key. Only the private stage becomes the release.
set -euo pipefail
umask 077
export LC_ALL=C PATH=/usr/bin:/bin
unset CDPATH
fail() { printf 'covenant-pack: %s\n' "$*" >&2; exit 1; }
(( $# == 3 || $# == 4 )) || fail 'usage: scripts/pack.sh INPUT OUTPUT ED25519_PRIVATE_PEM [SIGNED_BASE]'
root=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
sdk=${NIL_SDK:?Set NIL_SDK to the absolute Linux NIL SDK directory}
vm=$sdk/nilinterpreter
worker=$root/build/release.nil
rite=${COVENANT_PLAN:-"$root/build/covenant-plan.nil"}
[[ -x $vm && -f $worker && -f $rite ]] || fail 'build the publisher and plan rite first'
[[ -d $1 && ! -L $1 && -n $2 && ! -e $2 && ! -L $2 && -f $3 && ! -L $3 ]] ||
    fail 'expected a recipe directory, unused output path and regular signing key'
input=$(realpath -e -- "$1")
output=$(realpath -m -- "$2")
key=$(realpath -e -- "$3")
[[ $key != "$input/"* && $output != "$input/"* ]] || fail 'keep the key and output outside the input'
parent=$(dirname -- "$output")
stage=$(mktemp -d "$parent/.pack.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
trap 'exit 130' INT TERM HUP
out=$stage/release
mkdir "$out" "$out/objects"
publish() { "$vm" --no-ai --strict-bounds "$worker" -- "$@"; }
graph() { "$vm" --no-ai --strict-bounds "$rite" -- "$@"; }
verify() {
    openssl pkeyutl -verify -rawin -pubin -inkey "$stage/public" -in "$1" -sigfile "$2" >/dev/null ||
        fail 'invalid release signature'
}
openssl pkey -in "$key" -pubout -out "$stage/public"
openssl pkey -pubin -in "$stage/public" -text -noout | grep -Fxq 'ED25519 Public-Key:' ||
    fail 'expected an Ed25519 signing key'
base=-
if (( $# == 4 )); then
    [[ -d $4 && ! -L $4 ]] || fail 'expected a signed base directory'
    publish capture "$(realpath -e -- "$4")" "$stage"
    base=$stage/base
    verify "$base" "$stage/base.sig"
    graph verify "$base" >/dev/null
fi
# An explicitly supplied link must never be treated as absent, even if a
# platform directory listing omits it.
invalid=$(find "$input" -mindepth 1 -maxdepth 1 ! -type f -printf x -quit)
[[ -z $invalid ]] || fail 'recipe inputs must be regular files'
publish build "$input" "$out" "$base"
graph plan "$base" "$out/manifest"
shopt -s nullglob
for object in "$out"/objects/*; do
    # Refuse a key accidentally copied or linked into a named component.
    if cmp -s -- "$key" "$object"; then fail 'refusing to publish the signing key'
    else [[ $? == 1 ]] || fail 'failed to check signing key exclusion'; fi
    if grep -aEq -- '^-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY-----' "$object"; then
        fail 'private key marker in a component'
    else [[ $? == 1 ]] || fail 'failed to inspect component'; fi
done
openssl pkeyutl -sign -rawin -inkey "$key" -in "$out/manifest" -out "$out/manifest.sig"
verify "$out/manifest" "$out/manifest.sig"
sync "$out/manifest.sig" "$out/objects" "$out"
mv -nT -- "$out" "$output"
[[ ! -d $out ]] || fail 'output already exists'
sync "$parent"
printf 'published %s\n' "$output"
