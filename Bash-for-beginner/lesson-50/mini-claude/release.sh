#!/usr/bin/env bash
# release.sh VERSION [OUTDIR]: build mini-claude-VERSION.tar.gz and a .sha256 file next to it.
# The archive is REPRODUCIBLE: building the same source twice gives byte-identical files (same checksum).
set -euo pipefail

die() { printf 'release.sh: %s\n' "$*" >&2; exit 2; }

version=${1:-}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "usage: release.sh MAJOR.MINOR.PATCH [OUTDIR]"
out=${2:-.}

case ${BASH_SOURCE[0]} in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
root=$(cd -- "$here" && pwd -P)
mkdir -p -- "$out"
out=$(cd -- "$out" && pwd -P)
name=mini-claude-$version

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -- "$tmp/$name"
cp -R -- "$root/bin" "$root/lib" "$root/tests" "$root/tools.json" "$root/system.txt" "$root/README.md" \
    "$root/install.sh" "$root/release.sh" "$tmp/$name/"
printf '%s\n' "$version" > "$tmp/$name/VERSION"

flags=()
if tar --version 2> /dev/null | grep -q 'GNU tar'; then
    flags=(--sort=name --owner=0 --group=0 --numeric-owner --mtime='UTC 2020-01-01')   # same bytes every time
fi
tar "${flags[@]}" -cf - -C "$tmp" "$name" | gzip -n -9 > "$out/$name.tar.gz"          # gzip -n: no timestamp inside
( cd -- "$out" && sha256sum "$name.tar.gz" > "$name.tar.gz.sha256" )
echo "built $out/$name.tar.gz"
cat "$out/$name.tar.gz.sha256"
