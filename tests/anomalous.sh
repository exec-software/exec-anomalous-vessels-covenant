#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
# Accept an explicitly trusted inspector and an OS source snapshot.
set -euo pipefail
umask 077
unset COVENANT_MANAGER
root=$(cd "$(dirname "$0")/.." && pwd -P)
tool=${COVENANT_INSPECTOR:?Set COVENANT_INSPECTOR to the Anomalous xtask executable}
source_root=${ANOMALOUS_ROOT:?Set ANOMALOUS_ROOT to the matching checked-out source}
fixture=$source_root/crates/program-manifest/fixtures/console.nil
if [[ ! -e $source_root/crates/program-manifest ]]; then
    fixture=$source_root/crates/anomalous-program-manifest/fixtures/console.nil
fi
[[ $(sha256sum < "$fixture" | cut -c1-64) == 05486be07bb08311bc25f26f8566bf1d1d6e932b6d70cfef0d5b5525f40b45dd ]]
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
run() { "$root/covenant" "$work/store" "$@"; }
mkdir "$work/input"
image=$work/input/example-console
"$tool" program-manifest-pack "$fixture" "$image" > "$work/pack.json"
if "$tool" program-manifest-inspect "$image" none > "$work/out" 2>"$work/error"; then exit 1; fi
[[ ! -s $work/out ]]
grep -Fq 'manifest_ceiling' "$work/error"
echo 'The Anomalous inspector refused an empty service ceiling'
openssl genpkey -algorithm ED25519 -out "$work/key"
openssl pkey -in "$work/key" -pubout -out "$work/public"
run init example stable linux-x86-64 "$work/public" "$root/examples/console-health" "$tool"
for n in 1 2; do
    if (( n == 2 )); then printf 'invalid program\n' > "$image"; fi
    printf 'covenant-1 example stable linux-x86-64 %s\nexample-console v%s anpg1 -\n' "$n" "$n" > "$work/input/recipe"
    "$root/scripts/pack.sh" "$work/input" "$work/release$n" "$work/key" >/dev/null
    plan=$(run check "$work/release$n" | awk '$1=="plan" && NF==2 {print $2}')
    [[ $plan =~ ^[0-9a-f]{64}$ ]]
    if (( n == 2 )) && [[ -n ${DAK_ROOT:-} ]]; then
        "$DAK_ROOT/dimension" stage "$work/include" anomalous.covenant >/dev/null
        "$NIL_SDK/nilcompiler" -q --no-bundle -I "$work/include" -I "$NIL_SDK" \
            -o "$work/approval.nil" "$root/tests/admission.ny"
        generation=$(run status | awk '$1 == "generation" {print $2}')
        "$NIL_SDK/nilinterpreter" --no-ai --strict-bounds --memory-mode=safe \
            "$work/approval.nil" -- "$root/code/covenant.nildata" "$generation" "$plan"
    fi
    if (( n == 1 )); then
        run apply "$work/release1" "$plan"
        cmp "$image" "$(run resolve example-console)"
        cp "$work/store/head" "$work/good"
    else
        if run apply "$work/release2" "$plan" > "$work/out" 2> "$work/error"; then exit 1; fi
        grep -Fq 'isolated health gate failed' "$work/error"
        cmp "$work/good" "$work/store/head"
        run check | grep -Fx 'verified generation 1'
    fi
done
echo 'Admitted the console-only image without execution and retained it after a correctly signed invalid replacement'
