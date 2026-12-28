#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
# Run the real operator adapter against disposable stores and signed releases.
set -euo pipefail
umask 077
export LC_ALL=C
unset COVENANT_MANAGER
root=$(cd "$(dirname "$0")/.." && pwd -P)
cli=${COVENANT_CLI:-"$root/covenant"}
fail() { echo "transactions: $*" >&2; exit 1; }
[[ -x $cli ]] || fail "set COVENANT_CLI to the Covenant executable"
work=$(mktemp -d)
store=$work/store
pid=
cleanup() {
    if [[ -n $pid ]]; then
        kill -TERM "$pid" 2>/dev/null || :
        exec 7<&-
        wait "$pid" 2>/dev/null || :
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

run() { "$cli" "$store" "$@"; }
hash() { sha256sum < "$1" | cut -c1-64; }
plan() {
    local ticket
    ticket=$(run "$@" | awk '$1 == "plan" && NF == 2 { print $2 }') || fail "$1 failed"
    [[ $ticket =~ ^[0-9a-f]{64}$ ]] || fail "expected one plan digest from $1"
    printf '%s\n' "$ticket"
}
# A rejected operation cannot edit or silently reinitialize the selector.
refuse() {
    local reason=$1
    shift
    cp "$store/head" "$work/expected"
    if run "$@" > "$work/refusal" 2>&1; then fail "$1 unexpectedly succeeded"; fi
    grep -Fq -- "$reason" "$work/refusal" || { cat "$work/refusal" >&2; fail "expected $reason"; }
    cmp "$work/expected" "$store/head"
}
verify() {
    local generation=$1 highest=$2 directory=$3 receipt=$4
    run status > "$work/status"
    grep -Fxq "generation $generation" "$work/status"
    grep -Fxq "highest $highest" "$work/status"
    grep -Fxq "active $(hash "$directory/manifest")" "$work/status"
    grep -Fxq "receipt $receipt" "$work/status"
    run check > "$work/current"
    grep -Fxq "verified generation $generation" "$work/current"
    cmp "$(run resolve engine)" "$directory/objects/$(awk '$1=="engine"{print $5}' "$directory/manifest")"
    cmp "$(run resolve runtime)" "$work/runtime"
}

openssl genpkey -algorithm ED25519 -out "$work/key"
openssl genpkey -algorithm ED25519 -out "$work/other"
openssl pkey -in "$work/key" -pubout -out "$work/publisher"
sign() {
    openssl pkeyutl -sign -rawin -inkey "${2:-$work/key}" -in "$1/manifest" -out "$1/manifest.sig"
}
printf '#!/bin/sh\necho ready\n' > "$work/runtime"
runtime=$(hash "$work/runtime")
release() {
    local dir=$1 sequence=$2 mode=$3 engine
    mkdir -p "$dir/objects"
    printf '#!/bin/sh\necho %s\n' "$mode" > "$work/engine"
    engine=$(hash "$work/engine")
    cp "$work/engine" "$dir/objects/$engine"
    if [[ $sequence == 1 ]]; then cp "$work/runtime" "$dir/objects/$runtime"; fi
    {
        printf 'covenant-1 test stable linux-x86-64 %s\n' "$sequence"
        printf 'engine v%s api1 %s %s runtime@api1\n' "$sequence" "$(stat -c %s "$work/engine")" "$engine"
        printf 'runtime v1 api1 %s %s -\n' "$(stat -c %s "$work/runtime")" "$runtime"
    } > "$dir/manifest"
    sign "$dir"
}

cat > "$work/health" <<'HEALTH'
#!/bin/sh
set -eu
[ "$(/units/runtime)" = ready ]
case $(/units/engine) in
    good) ;;
    wait)
        # Signal arrival by holding the candidate inode. The test can hold
        # the runtime gate closed until it has interrupted the host adapter.
        exec 5</units/engine 6</units/runtime
        flock -s 5
        flock -x -w 20 6
        ;;
    *) exit 1 ;;
esac
HEALTH
chmod 700 "$work/health"
first=$work/first
next=$work/next
bad=$work/bad
future=$work/future
release "$first" 1 good
release "$next" 2 wait
release "$bad" 2 sick
release "$future" 3 good
engine=$(awk '$1=="engine"{print $5}' "$next/manifest")
init=(init test stable linux-x86-64 "$work/publisher" "$work/health")
run "${init[@]}" >/dev/null
initial=$(plan check "$first")
# Two installations with identical policies still have separate approvals.
other=$(store="$work/other-store"; run "${init[@]}" >/dev/null && plan check "$first")
refuse 'plan changed' apply "$first" "$other"
run apply "$first" "$initial" > "$work/applied"
verify 1 1 "$first" "$initial"
cp "$store/head" "$work/good"
ticket=$(plan check "$next")
later=$(plan check "$future")

# Refuse both signed releases outside the environment and untrusted inputs.
probe=$work/probe
cp -R "$next" "$probe"
sign "$probe" "$work/other"
refuse 'release signature refused' check "$probe"
truncate -s 63 "$probe/manifest.sig"
refuse 'signature length' check "$probe"
cp "$next/manifest.sig" "$probe/manifest.sig"
sed -i 's/ test / elsewhere /' "$probe/manifest"
refuse 'release signature refused' apply "$probe" "$ticket"
sign "$probe"
refuse 'release scope mismatch' check "$probe"
sed 's/runtime@api1/runtime@api2/' "$next/manifest" > "$probe/manifest"
sign "$probe"
refuse 'requires runtime@api2' check "$probe"
cp "$next"/{manifest,manifest.sig} "$probe/"
rm "$probe/objects/$engine"
refuse 'missing or unsafe release input' apply "$probe" "$ticket"
sed 's/wait/fake/' "$next/objects/$engine" > "$probe/objects/$engine"
refuse 'object digest or size mismatch' apply "$probe" "$ticket"
refuse 'plan changed' apply "$bad" "$ticket"
unhealthy=$(plan check "$bad")
refuse 'health gate failed' apply "$bad" "$unhealthy"
cmp "$work/good" "$store/head"
verify 1 1 "$first" "$initial"
echo 'Refused foreign approval, signature, scope, ABI, payload, plan and health failures without changing generation 1'

# The gate waits for an observable event, not an assumed staging duration.
# FD 7 belongs to the test only. Neither the adapter nor the health sandbox
# inherits the lock. The retry later runs the same policy with the gate open.
exec 7<"$store/objects/$runtime"
flock -s 7
"$cli" "$store" apply "$next" "$ticket" 7<&- > "$work/interrupted" 2>&1 &
pid=$!
deadline=$((SECONDS + 60))
while :; do
    if [[ -f $store/objects/$engine ]]; then
        if flock -xn -E 75 8 8<"$store/objects/$engine"; then
            :
        else
            [[ $? == 75 ]] || fail 'could not observe the health gate'
            break
        fi
    fi
    if ! kill -0 "$pid" 2>/dev/null || (( SECONDS >= deadline )); then
        cat "$work/interrupted" >&2
        fail 'health process did not reach the gate'
    fi
    sleep 0.05
done
refuse 'another transaction owns the store' apply "$next" "$ticket"
kill -TERM "$pid"
exec 7<&-
result=0
wait "$pid" || result=$?
pid=
[[ $result == 130 || $result == 143 ]] || { cat "$work/interrupted" >&2; fail 'expected interruption'; }
cmp "$work/good" "$store/head"
verify 1 1 "$first" "$initial"
echo 'Interrupted the private adapter during health validation, refused concurrent apply and preserved generation 1'

run apply "$next" "$ticket" > "$work/applied"
verify 2 2 "$next" "$ticket"
refuse 'plan changed' apply "$future" "$later"
refuse 'sequence must advance' apply "$next" "$ticket"
restore=$(plan rollback)
refuse 'plan changed' rollback "$ticket"
run rollback "$restore" > "$work/applied"
verify 3 2 "$first" "$restore"
refuse 'release sequence already used' apply "$next" "$ticket"
# Reusing the first manifest cannot revive an approval from generation 1.
refuse 'plan changed' apply "$future" "$later"
echo 'Retried successfully, refused stale and replayed plans, and restored the known-good bytes at generation 3'

# A malformed selector must fail closed. Only this fixture copies back its
# own undamaged head after checking that the adapter did not attempt repair.
cp "$store/head" "$work/saved"
sed -i 's/ 3 2 / 4 2 /' "$store/head"
refuse 'selector or policy changed' status
refuse 'selector or policy changed' resolve engine
refuse 'selector or policy changed' apply "$next" "$ticket"
cp "$work/saved" "$store/head"
printf '\0' >> "$store/head"
refuse 'invalid selector bytes' check
cp "$work/saved" "$store/head"
verify 3 2 "$first" "$restore"
echo 'Detected selector corruption and reverified the original installation'
