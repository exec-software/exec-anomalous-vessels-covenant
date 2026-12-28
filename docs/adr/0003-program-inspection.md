# 0003 · Pin the program inspector separately from the candidate

Accepted for the hosted console fixture on 2026-12-28.

## Context

A publisher signature covers the submitted component bytes. It cannot
decide which kernel services a program may receive. Even an attended
approval for those exact bytes cannot expand the operator's service ceiling.

## Decision

Allow an operator to provision a separate trusted inspection executable
at initialization. Include its bytes in the installation policy digest.
Mount it read-only at `/inspector` inside the same isolated health namespace.
The example accepts exactly one console component, requires the existing
Anomalous host inspector to derive the console-only profile, compares
the image digest and requires evidence that the program did not run.
A refused inspection leaves the selected generation unchanged.

Do not import a package's own inspector, use the package signature as a
grant, or present this fixture as a live kernel decision. An automatically
selected universal inspector would conflate incompatible program formats.

## Tradeoffs

The operator must provision a compatible, trusted inspector, like the
health program itself. Missing, changed or incompatible tools fail closed.
Each different format needs an explicit health policy. Final authority
for a running guest remains with the OS broker and kernel.

## Verification

Run `tests/anomalous.sh` as described in the [guide](../../readme.md#verification).
The split workspace supplies `crates/program-manifest/fixtures/console.nil`.
An older workspace without that unit uses `crates/anomalous-program-manifest`.
Both layouts must supply the same pinned bytes. Initialize the program
manifest unit before testing a split checkout.

The test checks refusal under an empty ceiling and the valid console-only case.
It signs an invalid replacement and verifies that the host keeps generation
one. With `DAK_ROOT` set, also test the attended approval and replay checks
for that exact candidate through the staged Dimension kit.
