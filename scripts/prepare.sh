#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
plan=${COVENANT_PLAN_ROOT:-"$root/../../rite/covenant-plan"}
pin=5564a8fc3f5db22d84c20db6a4c220ff3efa2808
[[ $(git -C "$plan" rev-parse HEAD) == "$pin" && -z $(git -C "$plan" status --porcelain --untracked-files=normal) ]] ||
    { echo "Provide the clean Covenant Plan checkout at $pin in COVENANT_PLAN_ROOT" >&2; exit 1; }
"$root/scripts/build.sh"
"$plan/scripts/build.sh" "$root/build/covenant-plan.nil"
printf 'Built the local bootstrap and Covenant Plan at %s\n' "$pin"
