# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
# Sourced only by the private operator adapter. Fail closed without isolation.
sandbox() (
    ulimit -c 0
    ulimit -f 8192
    ulimit -v 2097152
    ulimit -t 25
    exec 9<&- 8<&-
    exec timeout -k 2 35 bwrap --die-with-parent --new-session --unshare-all \
        --unshare-user --disable-userns --cap-drop ALL --clearenv --setenv PATH /usr/bin:/bin \
        --setenv HOME /tmp --setenv LC_ALL C --ro-bind /usr/bin /usr/bin \
        --ro-bind /usr/lib /usr/lib --ro-bind /usr/lib64 /usr/lib64 \
        --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
        --dev /dev --proc /proc --size 134217728 --tmpfs /tmp --chdir /tmp \
        --ro-bind "$vm" /nil \
        --ro-bind "$1/.manifest" /manifest "${@:2}" </dev/null
)

# A managed copy may refuse a transition, but can never grant a privilege
# or mutate a store. The installed bootstrap independently computes the
# expected digest. Recovery never requires launching the outgoing manager.
managed_review() {
    local manager=$1 candidate=$2 reply
    local service=$manager/exec-anomalous-vessels-covenant
    local planner=$manager/exec-anomalous-rite-covenant-plan
    [[ -L $service && -L $planner ]] || fail 'Covenant needs its vessel and plan rite'
    local -a mounts=(--ro-bind "$store/head" /head --ro-bind "$service" /vessel --ro-bind "$planner" /plan)
    local -a query=(verify /manifest)
    if [[ $operation == update ]]; then
        query=(plan - /manifest)
        if [[ $current != - ]]; then
            mounts+=(--ro-bind "$current" /old)
            query=(plan /old /manifest)
        fi
    fi
    sandbox "$candidate" "${mounts[@]}" /nil --no-ai --strict-bounds /plan -- "${query[@]}" \
        >/dev/null 2>"$work/review-error" || fail 'managed plan rite refused the generation'
    sandbox "$candidate" "${mounts[@]}" /nil --no-ai --strict-bounds /vessel -- \
        preview /head "$policy" "$operation" "$target" "$sequence" >"$work/reply" 2>"$work/review-error" ||
        fail 'managed vessel failed its transaction check'
    printf '%s\n' "$plan" | cmp -s - "$work/reply" || fail 'managed vessel disagreed with the bootstrap'
    printf 'managed-review %s\n' "${manager##*/}"
}

exec_anomalous_vessels_covenant_health() {
    local candidate=$1 manager selected state key label
    if [[ $environment == covenant ]]; then
        if [[ $operation == update && $active != - ]]; then
            managed_review "$store/generations/$active" "$candidate"
        fi
        # Test both new units as a pair, even on a one-unit release.
        managed_review "$candidate" "$candidate"
    elif [[ $operation == update && -n ${COVENANT_MANAGER:-} ]]; then
        manager=$(realpath -e -- "$COVENANT_MANAGER")
        owned_dir "$manager"
        exec 8<"$manager"
        flock -sn 8 || fail 'the package manager is being updated'
        key=$(policy_for "$manager")
        read -r label _ < "$manager/scope"
        [[ $label == covenant ]] || fail 'wrong manager environment'
        owned_dir "$manager/objects"
        owned_dir "$manager/generations"
        owned_file "$manager/head" 600
        state=$(ny show "$manager/head" "$key")
        read -r _ _ _ _ selected _ _ <<< "$state"
        digest_ok "$selected" || fail 'no managed service is active'
        validate_tree "$manager" "$selected"
        managed_review "$manager/generations/$selected" "$candidate"
    fi
    local -a bindings=(--dir /units --ro-bind "$store/health" /health)
    if [[ -f $store/inspector ]]; then bindings+=(--ro-bind "$store/inspector" /inspector); fi
    local component
    for component in "$candidate"/*; do
        bindings+=(--ro-bind "$component" "/units/${component##*/}")
    done
    sandbox "$candidate" "${bindings[@]}" /health >"$work/health-log" 2>&1 ||
        fail 'isolated health gate failed, current generation retained'
    printf 'health passed\n'
}
