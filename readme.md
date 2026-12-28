# Covenant

Covenant updates an Anomalous environment one component at a time. A signed
release describes the **complete** set. A compiler-only update can reuse
the interpreter already on disk. One durable selector changes only after
the complete candidate passes an operator-supplied health check.

This is a Linux x86-64 hosted preview. Use a private test directory. It
does not install the running OS, exchange boot slots or grant kernel rights.

## Build the bootstrap

Use an absolute Linux [NIL SDK](https://github.com/exec-software/exec-nilf/tree/76668871ca2a4da85434397f6640cb777ea52cdb)
directory and the independently versioned
[Covenant Plan rite](https://github.com/exec-software/exec-anomalous-rite-covenant-plan/tree/5564a8fc3f5db22d84c20db6a4c220ff3efa2808).
The tested host has Bash 5, GNU coreutils, Git, util-linux, OpenSSL 3,
Bubblewrap with unprivileged user namespaces, and a merged `/usr`.
The bootstrap checks the rite's Git pin and the hashes of the two
consumed files. A Djinn source archive also works without Git metadata.
Run these commands from the vessel checkout.

```bash
export NIL_SDK=/absolute/path/to/sdk
git clone --branch sdk/hosted-covenant https://github.com/exec-software/exec-anomalous-rite-covenant-plan.git ../covenant-plan
git -C ../covenant-plan checkout --detach 5564a8fc3f5db22d84c20db6a4c220ff3efa2808
export COVENANT_PLAN_ROOT="$PWD/../covenant-plan"
scripts/prepare.sh
./covenant --help
```

Inside the Anomalous root or the paired source kit, skip the clone and
checkout steps. The default rite path is `../../rite/covenant-plan`.
The [Execute starter](https://github.com/exec-software/exec/tree/b1544f1ca078d34c90cca51ac9e07c5f2b9795e1)
provides Djinn. Each repository owns its own version and source archive.

## Publish a release

[Create and sign a full or incremental release](docs/releasing.md) with
`scripts/pack.sh`. A complete recipe pins every unit. The publisher can
inherit unchanged rows from a signed base and ships only new objects.
Use `scripts/pack-manager.sh` to package Covenant's own two components.

## Check, apply and restore

An operator provisions a fresh store with a public key obtained independently
of the release. Supply a trusted executable that checks the required units
at `/units/NAME` in a disposable Linux namespace. A nonzero exit, timeout or
missing isolation refuses activation. The executable is copied into host
policy at initialization. The publisher cannot choose the health program.

```bash
./covenant "$store" init nilf stable linux-x86-64 "$publisher_pem" "$health"
./covenant "$store" check "$release"
# Read the complete plan, then pass its final 64-character digest.
./covenant "$store" apply "$release" "$reviewed_digest"
./covenant "$store" status
./covenant "$store" check
./covenant "$store" resolve exec-nilf-compiler exec-nilf-interpreter
./covenant "$store" rollback
./covenant "$store" rollback "$reviewed_rollback_digest"
```

`status` reads the selector. `check` without a release also checks the
active manifest, bindings and object bytes. With a local release it
authenticates the signed selection and checks needed payloads without
installing them. No check starts publisher code. Ask for all required names
in one `resolve` call. Returned paths share a generation and remain stable
across later updates. A reader can finish using the old installation.

`rollback` previews the most recent recovery point. To skip a damaged
one, choose a hash from `status` and run `rollback --to HASH`, then
`rollback --to HASH DIGEST` after review. The store remembers up to four
previous selections. Rollback consumes the chosen entry and newer skipped
ones. It advances the local generation and preserves the highest channel
sequence. It never rolls back user data.

## Updating Covenant

Keep the trusted bootstrap, SDK and local trust policy outside the managed
store. In an environment named `covenant` use components
`exec-anomalous-vessels-covenant` and `exec-anomalous-rite-covenant-plan`
for the two separately built Ny programs. Their payloads are the loose
`build/covenant.nil` and `build/covenant-plan.nil` files. The bootstrap
runs both the active and proposed pairs in isolation for a forward change.
The new pair must validate the selection and agree on the exact digest.
Recovery can skip a broken active pair. Set `COVENANT_MANAGER` to that
store when applying updates to other stores to require its active pair's
additional review. Without it, the pinned bootstrap provides the local service.

## Authority and limits

The local account owns the private installation and is trusted. A digest
identifies what was reviewed. Knowing it cannot establish a person's identity.
A shared service must check current authority separately. The
[Dimension contract](https://github.com/exec-software/exec-anomalous-dimension/pull/7)
binds checks, updates and rollbacks to a host-supplied subject and generation.
The operator CLI is not an agent endpoint. Do not expose the signing key,
store paths or shell to untrusted clients.

See [ADR 0001](docs/adr/0001-activation.md) for the failure model, health
boundary, and recovery. A valid signature does not establish code quality.
The preview has no malware detection, automatic network transport, garbage
collection, mutable-data migrations or native boot integration.

## Verification

Run `scripts/test.sh` to exercise publishing, transaction failures and
manager recovery. The compiler demo is an optional end-to-end check.

- `tests/pack.sh` signs full and incremental catalogues and refuses invalid inputs.
- `tests/transactions.sh` interrupts activation and checks recovery,
  concurrent writers, bad signatures, stale approvals and damaged state.
- `tests/self-update.sh` exercises manager upgrades and restores an earlier
  working pair after damage to the latest two workers.
- `tests/anomalous.sh` uses `ANOMALOUS_ROOT` and a corresponding
  `COVENANT_INSPECTOR` (the trusted Anomalous `xtask` executable) with
  `jq` to exercise service ceilings without launching the image. Supply
  `DAK_ROOT` to include an attended check through the hosted SDK. The
  [console policy](examples/console-health) uses the optional final
  `init` argument, an operator-provided executable mounted at `/inspector`.
  See [ADR 0003](docs/adr/0003-program-inspection.md).
- `tests/compiler-demo.sh ORIGINAL_SDK UPDATED_SDK` takes two trusted Linux
  SDKs with different compilers and the same interpreter. Its isolated
  health program compiles and runs a Ny fixture without the standard
  library. Only the changed compiler is included in the second release.
  Fixture release numbers are local to this test.

Distributed under the [MIT license](license).
