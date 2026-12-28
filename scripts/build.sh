#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
sdk=${NIL_SDK:?Set NIL_SDK to the absolute Linux NIL SDK directory}
output=${1:-"$root/build/covenant.nil"}
mkdir -p -- "$(dirname -- "$output")"
"$sdk/nilcompiler" -q --no-bundle -I "$sdk" -o "$output" "$root/code/main.ny"
"$sdk/nilcompiler" -q --no-bundle -I "$sdk" -o "$(dirname -- "$output")/release.nil" "$root/code/release.ny"
