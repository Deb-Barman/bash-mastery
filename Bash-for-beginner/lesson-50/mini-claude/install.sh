#!/usr/bin/env bash
# install.sh: install mini-claude under a PREFIX (default ~/.local) and create a launcher in PREFIX/bin.
#   ./install.sh                     install to ~/.local
#   ./install.sh --prefix DIR        install somewhere else (no root needed)
#   ./install.sh --uninstall         remove it again
set -euo pipefail

die() { printf 'install.sh: %s\n' "$*" >&2; exit 2; }

PREFIX=$HOME/.local UNINSTALL=0
while (( $# )); do
    case $1 in
        --prefix) (( $# >= 2 )) || die "--prefix needs a folder"; PREFIX=$2; shift 2 ;;
        --uninstall) UNINSTALL=1; shift ;;
        -h | --help) sed -n '2,5p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) die "unknown option: $1" ;;
    esac
done

case ${BASH_SOURCE[0]} in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
SRC=$(cd -- "$here" && pwd -P)
DEST=$PREFIX/share/mini-claude

if (( UNINSTALL )); then
    rm -rf -- "$DEST" "$PREFIX/bin/mini-claude"
    echo "removed $DEST and $PREFIX/bin/mini-claude"
    exit 0
fi

command -v python3 > /dev/null 2>&1 || die "python3 is required"
command -v curl > /dev/null 2>&1 || die "curl is required"

mkdir -p -- "$PREFIX/bin" "$PREFIX/share"
rm -rf -- "$DEST.new"
mkdir -- "$DEST.new"
cp -R -- "$SRC/bin" "$SRC/lib" "$SRC/tools.json" "$SRC/system.txt" "$SRC/README.md" "$DEST.new/"
[[ -f $SRC/VERSION ]] && cp -- "$SRC/VERSION" "$DEST.new/"
rm -rf -- "$DEST"
mv -- "$DEST.new" "$DEST"                                  # swap in one step: no half-installed state

printf '#!/usr/bin/env bash\nexec %q "$@"\n' "$DEST/bin/mini-claude" > "$PREFIX/bin/mini-claude"
chmod +x -- "$PREFIX/bin/mini-claude" "$DEST/bin/mini-claude"
echo "installed to $DEST"
echo "launcher:   $PREFIX/bin/mini-claude"
case :$PATH: in *":$PREFIX/bin:"*) ;; *) echo "note: add $PREFIX/bin to your PATH" ;; esac
