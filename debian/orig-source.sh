#!/bin/bash
# Fetch the upstream tarball, verify it against upstream's published sum, and
# put it where dpkg-buildpackage expects the orig tarball.
#
# NOTE THE ASSET NAME. Upstream publishes both "atuin-..." and
# "atuin-server-..." tarballs for every target; this packages the CLIENT. The
# server is a separate program for self-hosting sync and has no business in
# this package.
#
# Upstream's sum covers the TARBALL, as ruff's and uv's do - worth checking
# rather than assuming, since zellij's upstream publishes a sum covering the
# binary INSIDE the archive and checksumming the wrong one makes a good
# download look like tampering.
set -euo pipefail

version="${1:?usage: $0 <upstream-version>}"
here="$(cd "$(dirname "$0")" && pwd)"
target="atuin-x86_64-unknown-linux-musl.tar.gz"
base="https://github.com/atuinsh/atuin/releases/download/v${version}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cd "$work"
echo "fetching $target and its .sha256" >&2
curl -fsSL -o "$target" "${base}/${target}"
curl -fsSL -o "${target}.sha256" "${base}/${target}.sha256"

echo "verifying against upstream's published sum" >&2
sha256sum --check --strict "${target}.sha256"

cp "${target}.sha256" "$here/upstream/checksums"
cp "$target" "$here/../../atuin_${version}.orig.tar.gz"
echo "wrote ../atuin_${version}.orig.tar.gz" >&2

echo "NOTE: debian/upstream/binary-sha256 is NOT updated by this script." >&2
echo "After unpacking the new orig, refresh it with:" >&2
echo "  sha256sum atuin > debian/upstream/binary-sha256" >&2
echo >&2
echo "AND NEVER PACKAGE AN OLDER atuin THAN IS ALREADY DEPLOYED: it migrates" >&2
echo "its database forward and refuses to open one newer than itself." >&2
