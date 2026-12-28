#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
plan=${COVENANT_PLAN_ROOT:-"$root/../../rite/covenant-plan"}
pin=5564a8fc3f5db22d84c20db6a4c220ff3efa2808
if [[ -e $plan/.git ]]; then
    [[ $(git -C "$plan" rev-parse HEAD) == "$pin" && -z $(git -C "$plan" status --porcelain --untracked-files=normal) ]] ||
        { echo "Provide the clean Covenant Plan checkout at $pin in COVENANT_PLAN_ROOT" >&2; exit 1; }
fi
# Djinn source archives have no .git. Pin the only two consumed files
# independently of the checkout and never launch a script from the input.
(
    cd "$plan"
    [[ -f code/main.ny && ! -L code/main.ny && -f version && ! -L version ]]
    sha256sum -c --quiet <<'INPUTS'
fb16e0021fb75d18d8e98e0f91a6bc14eb6a17376cb9e33d42ccc8fa053824af  code/main.ny
a1df8d626a0247f3e17091a6dd9bce0cb561a080689b614cb3f9f5488056f440  version
INPUTS
)
"$root/scripts/build.sh"
"$NIL_SDK/nilcompiler" -q --no-bundle -I "$NIL_SDK" -o "$root/build/covenant-plan.nil" "$plan/code/main.ny"
printf 'Built the local bootstrap and Covenant Plan at %s\n' "$pin"
