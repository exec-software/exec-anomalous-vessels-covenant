# 0002 · Publish a complete selection and only its missing objects

Accepted for the hosted publisher on 2026-12-28.

## Context

The release authority must be able to replace a compiler without rebuilding
the interpreter, or ship one Covenant unit independently. A directory of
changed files alone cannot tell the operator what will remain installed.

## Decision

Write a full, sorted recipe for one environment, channel, platform and
release sequence. Put raw payloads for new or changed units beside it.
The Ny publisher opens the recipe directory by identity, reads bounded
regular files, and constructs the complete catalogue. Allow omitted
payloads only for unchanged entries in a verified prior catalogue signed
by the same key. Deduplicate by exact SHA-256, including objects provided
by the base. The plan rite rechecks the entire graph and transition
before OpenSSL signs the final catalogue. Stage privately, verify the
signature, then publish to a fresh destination.

The bootstrap checks the pinned plan source and version by digest even
in an extracted source kit. It compiles the input with the local toolchain
without running the supplied rite build script.

Each release uses the same format, including Covenant itself. Each
component has its own Execute version. A consumer missing objects that
were omitted from the delta must obtain the verified full payloads first.
A catalogue does not select a mutable repository branch.

## Tradeoffs

An explicit recipe makes removals visible during review but still permits
an operator to omit a required unit. Health checks must cover the program's
essential behavior. Updating dependencies or rebuilding different bytes
at an unchanged version is refused. A changed ABI can require coordinated
releases. Private key comparisons and PEM marker checks help catch
packaging mistakes. No claim of general secret or malware detection is made.

## Verification

Run `tests/pack.sh` for full and incremental releases, shared objects,
tampered bases, unexpected inputs, keys and ABI mismatch. Run
`tests/compiler-demo.sh` with two compatible SDKs. Compare the installed
compiler and interpreter bytes before update, after update and after rollback.
The managed-pair fixture in `tests/self-update.sh` also uses this publisher.
