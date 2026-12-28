# Publish a local channel

The publisher accepts a dedicated input directory, a fresh output path,
an Ed25519 private PEM outside both trees and an optional signed base
release directory. Keep the private key on a trusted publishing host.
Provision its public key independently on the installation host.

After [building the tools](../readme.md#build-the-bootstrap), try this
small fixture in a private scratch directory. The version numbers in it
are examples for this channel.

```bash
set -eu
umask 077
demo=$(mktemp -d)
openssl genpkey -algorithm Ed25519 -out "$demo/key"
openssl pkey -in "$demo/key" -pubout -out "$demo/public"
mkdir "$demo/one" "$demo/two"
printf 'covenant-1 tools stable linux-x86-64 1\ncompiler v1 cli runtime@vm\nruntime v1 vm -\n' > "$demo/one/recipe"
printf '#!/bin/sh\necho matches\n' > "$demo/one/compiler"
printf 'vm\n' > "$demo/one/runtime"
scripts/pack.sh "$demo/one" "$demo/release-1" "$demo/key"

printf 'covenant-1 tools stable linux-x86-64 2\ncompiler v2 cli runtime@vm\nruntime v1 vm -\n' > "$demo/two/recipe"
printf '#!/bin/sh\n# second version\necho matches\n' > "$demo/two/compiler"
scripts/pack.sh "$demo/two" "$demo/release-2" "$demo/key" "$demo/release-1"
cat > "$demo/health" <<'HEALTH'
#!/bin/sh
set -eu
test "$(cat /units/runtime)" = vm
test "$(/units/compiler)" = matches
HEALTH
chmod 700 "$demo/health"
./covenant "$demo/store" init tools stable linux-x86-64 "$demo/public" "$demo/health"
./covenant "$demo/store" check "$demo/release-1"
```

Review the final `plan` digest. Apply it with
`./covenant "$demo/store" apply "$demo/release-1" DIGEST`. Repeat the
check and apply for `release-2`. Its objects directory contains only
the second compiler. The full signed manifest still covers the runtime.
Use `rollback` to review a return to the first installation.

## Format and policy

The first line of `recipe` is `covenant-1 ENV CHANNEL PLATFORM SEQUENCE`.
Every following line is `NAME VERSION ABI REQUIRES`. Use a single ASCII
space, LF after every line, and sort by component name in byte order.
Use one through 128 components. Identifiers start with a lowercase
letter and use lowercase letters, digits and hyphens, up to 64 bytes.
The word `recipe` is reserved as an input filename. Use rolling versions
such as `v1` or `v2-rc.1`. List dependency edges as `name@abi`, separated
by commas, or `-` for none. ABI identifiers express compatibility asserted
by the publisher. The signed manifest pins exact versions, lengths and hashes.

Change the channel sequence on every release. Keep every desired package
in the recipe. Omitting a row requests removal. Omit an unchanged payload
file when supplying a signed base. A complete release without a base needs
all payloads. Supply only raw regular files named exactly like the units.
The manifest limit is 64 KiB and each object is 1 byte through 512 MiB.
The host does not unpack archives. A local release has `manifest`,
`manifest.sig` and `objects/SHA256` for each supplied object.

## The manager is a managed environment

`scripts/pack-manager.sh OUTPUT KEY SEQUENCE [SIGNED_BASE]` uses the two
independent version files and the pinned plan checkout. Install this release
in an environment named `covenant` on `stable linux-x86-64`. A health check
can require both named files on `/units`. The bootstrap separately exercises
the candidate pair's actual transaction preview. The stable recovery tools
and the operator's public key remain outside that environment.

See [ADR 0002](adr/0002-offline-publisher.md) for the authority and
publication tradeoffs.
