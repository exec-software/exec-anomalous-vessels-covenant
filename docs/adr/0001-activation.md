# 0001 · Publish complete verified generations through a durable selector

Accepted for the Linux host preview on 2026-12-28.

## Context

A distribution can change one component while preserving many others.
Replacing files in place can strand a running installation after a partial
copy. Requiring an entire SDK download for every fix makes the component
boundary ineffective. The updater also needs an independent recovery path.

## Decision

Use separate Ny units for [graph planning](https://github.com/exec-software/exec-anomalous-rite-covenant-plan)
and activation. Bind an installation to an environment, channel, platform,
random identity, Ed25519 public key and local health executable. The Linux
adapter uses OpenSSL to authenticate a bounded snapshot of the exact
manifest. It never treats a package as an installer or accepts a path
from its contents. Ny measures each regular object using a rooted snapshot
and publishes the same bytes to private storage. Check signatures, names,
dependencies and versions before using any row.

The host serializes access with an advisory lock on the store directory.
Every generation maps signed names to immutable-by-convention objects.
Sync objects, bindings, metadata and directories before selecting a
generation. A failed check can leave unselected files. A later attempt
can reuse them only after verification. Readers resolve all required
names under one lock. Old directories stay in place.

The Ny selector stores the policy digest, generation, channel sequence
high-water mark, active manifest digest, up to four previous digests and
the last successful plan digest. Its checksum detects accidental damage.
The approval digest binds the entire previous state, action, sequence and
proposed manifest. Check it again under the lock before one durable
replacement. An error after rename can mean publication happened. Stop,
inspect `status` and `check`, and reconcile before retrying. Never
silently reinitialize a missing or corrupt selector. Restore the trusted
store backup if the selector itself is lost.

A local mandatory health gate runs before publication in a bounded
Bubblewrap process with read-only candidate files, host system binaries
and libraries, a fresh temporary filesystem and no network or live store
mount. The operator chooses what to test. Never execute publisher-defined
hooks with host authority. In the managed environment, run the selected
worker and plan rite as isolated additional checks. The independent
bootstrap verifies all decisions and can restore a known-good selection
without starting the outgoing manager. Keep the bootstrap, VM and trust
anchor independently recoverable. Updating that trusted base is separate
from replacing a managed worker.

## Tradeoffs

The OS adapter needs a trusted Linux owner and protected ancestors on
a local filesystem with functioning locks, atomic rename and directory
sync. POSIX permissions and the checksum cannot resist a compromised
owner or host. There is no hardware monotonic counter. The sequence
floor covers the entire signed channel. Component version checks compare
the active and proposed selections. A release authority must enforce
lifelong version uniqueness across removal and rollback. A complete
catalogue may intentionally remove units. Review removals and require
essential operations in the health check.

Disk use grows until an administrator retires old objects offline. Host
tests cannot establish that every future workload succeeds. Recovery
rechecks the target and requires operator approval. User state and
irreversible migrations are outside this protocol. The CLI never restores
the DAK inventory database or decrements its object version. Rebuild
derived launch records for the new generation and retire stale grants.
The native kernel, protected broker, SBOM and transparency enforcement
remain separate qualification work.

## Verification

Run the tests in the [project guide](../../readme.md#verification).
Verify a single-component transfer, a rejected candidate, stable paths
for old readers and recovery without either of the damaged workers.
Check the resulting selector revision and channel high-water mark.
