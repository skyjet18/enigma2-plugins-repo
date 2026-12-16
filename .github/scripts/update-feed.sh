#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 4 ]; then
	echo "Usage: $0 <repository> <skin-source> <plugin-source> <version>" >&2
	exit 1
fi

repository=$1
skin=$2
plugin=$3
version=$4
feed="$repository/feed"
sources=$(mktemp)
trap 'rm -f "$sources"' EXIT

printf 'skin-PLiHD %s\nmakemepli %s\n' \
	"$(git -C "$skin" rev-parse HEAD)" \
	"$(git -C "$plugin" rev-parse HEAD)" > "$sources"

shopt -s nullglob
skin_packages=("$feed"/enigma2-plugin-skins-plihd-fullnighthd_*_all.ipk)
plugin_packages=("$feed"/enigma2-plugin-systemplugins-makemepli_*_all.ipk)
if cmp -s "$sources" "$repository/sources.txt" &&
	[ "${#skin_packages[@]}" -gt 0 ] &&
	[ "${#plugin_packages[@]}" -gt 0 ] &&
	gzip -t "$feed/Packages.gz"; then
	echo "Package sources have not changed."
	exit 0
fi

make -C "$plugin" check
mkdir -p "$feed"
"$skin/build_ipk.sh" "$version" "$feed"
python3 "$plugin/tools/build_ipk.py" --version "$version"
cp "$plugin/dist/enigma2-plugin-systemplugins-makemepli_${version}_all.ipk" "$feed/"

(
	cd "$feed"
	dpkg-scanpackages --type ipk . /dev/null |
		sed 's/^SHA256: /SHA256sum: /' |
		gzip -n > Packages.gz
)
cp "$sources" "$repository/sources.txt"
