#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
# Assemble the two reviewed Ny programs into an ordinary signed release.
set -euo pipefail
umask 077
(( $# == 3 || $# == 4 )) || {
    echo 'Usage: scripts/pack-manager.sh OUTPUT ED25519_PRIVATE_PEM SEQUENCE [SIGNED_BASE]' >&2
    exit 2
}
root=$(cd "$(dirname "$0")/.." && pwd -P)
plan=${COVENANT_PLAN_ROOT:-"$root/../../rite/covenant-plan"}
[[ $3 =~ ^[1-9][0-9]{0,9}$ ]] || { echo 'Expected a positive release sequence' >&2; exit 2; }
"$root/scripts/prepare.sh"
input=$(mktemp -d)
trap 'rm -rf -- "$input"' EXIT
vessel=exec-anomalous-vessels-covenant
rite=exec-anomalous-rite-covenant-plan
cp "$root/build/covenant.nil" "$input/$vessel"
cp "$root/build/covenant-plan.nil" "$input/$rite"
{
    echo "covenant-1 covenant stable linux-x86-64 $3"
    echo "$rite $(<"$plan/version") ny1 -"
    echo "$vessel $(<"$root/version") ny1 $rite@ny1"
} > "$input/recipe"
"$root/scripts/pack.sh" "$input" "$1" "$2" "${@:4}"
