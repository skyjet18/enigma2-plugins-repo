#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 6 ]; then
	echo "Usage: $0 <repository> <skin-source> <plugin-source> <version> <archivczsk-source> <csfd-directory>" >&2
	exit 1
fi

repository=$(cd "$1" && pwd)
skin=$2
plugin=$3
version=$4
archiv=$5/build/ipk
csfd_directory=$6
feed="$repository/feed"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

metadata=$(python3 -c '
import re
import sys
import xml.etree.ElementTree as ET

root = ET.parse(sys.argv[1]).getroot()
version = root.get("version", "")
date = root.get("date", "")
if root.tag != "app" or not re.fullmatch(r"[0-9][A-Za-z0-9.+~-]*", version) or not re.fullmatch(r"[0-9]{8}", date):
    raise ValueError("Invalid ArchivCZSK release metadata")
print(version, date)
' "$archiv/latest.xml")
read -r archiv_version archiv_date <<< "$metadata"
archiv_name="archivczsk_${archiv_version}-${archiv_date}.ipk"
archiv_ipk="$archiv/$archiv_name"
if [ "$(dpkg-deb -f "$archiv_ipk" Package)" != "enigma2-plugin-extensions-archivczsk" ] ||
	[ "$(dpkg-deb -f "$archiv_ipk" Version)" != "$archiv_version" ]; then
	echo "ArchivCZSK package metadata does not match latest.xml" >&2
	exit 1
fi

shopt -s nullglob
csfd_packages=("$csfd_directory"/enigma2-plugin-extensions-csfd_*.ipk)
if [ "${#csfd_packages[@]}" -ne 1 ]; then
	echo "Expected exactly one CSFD IPK" >&2
	exit 1
fi
csfd_ipk=${csfd_packages[0]}
csfd_name=${csfd_ipk##*/}
if [ "$(dpkg-deb -f "$csfd_ipk" Package)" != "enigma2-plugin-extensions-csfd" ]; then
	echo "Invalid CSFD package metadata" >&2
	exit 1
fi

printf 'skin-PLiHD %s\nmakemepli %s\n' \
	"$(git -C "$skin" rev-parse HEAD)" \
	"$(git -C "$plugin" rev-parse HEAD)" > "$work/built-sources"
cat "$work/built-sources" > "$work/sources"
printf 'archivczsk %s %s\n' "$archiv_name" \
	"$(sha256sum < "$archiv_ipk" | cut -d ' ' -f 1)" >> "$work/sources"
printf 'csfd %s %s\n' "$csfd_name" \
	"$(sha256sum < "$csfd_ipk" | cut -d ' ' -f 1)" >> "$work/sources"
[ ! -f "$repository/sources.txt" ] || head -n 2 "$repository/sources.txt" > "$work/previous-built-sources"

skin_packages=("$feed"/enigma2-plugin-skins-plihd-fullnighthd_*_all.ipk)
plugin_packages=("$feed"/enigma2-plugin-systemplugins-makemepli_*_all.ipk)
if cmp -s "$work/sources" "$repository/sources.txt" &&
	[ "${#skin_packages[@]}" -gt 0 ] &&
	[ "${#plugin_packages[@]}" -gt 0 ] &&
	cmp -s "$archiv_ipk" "$feed/$archiv_name" &&
	cmp -s "$csfd_ipk" "$feed/$csfd_name" &&
	gzip -t "$feed/Packages.gz"; then
	echo "Package sources have not changed."
	exit 0
fi

mkdir -p "$feed"
if ! cmp -s "$work/built-sources" "$work/previous-built-sources" ||
	[ "${#skin_packages[@]}" -eq 0 ] || [ "${#plugin_packages[@]}" -eq 0 ]; then
	make -C "$plugin" check
	"$skin/build_ipk.sh" "$version" "$feed"
	python3 "$plugin/tools/build_ipk.py" --version "$version"
	cp "$plugin/dist/enigma2-plugin-systemplugins-makemepli_${version}_all.ipk" "$feed/"
fi
if ! cmp -s "$archiv_ipk" "$feed/$archiv_name"; then
	cp "$archiv_ipk" "$feed/$archiv_name"
fi
if ! cmp -s "$csfd_ipk" "$feed/$csfd_name"; then
	cp "$csfd_ipk" "$feed/$csfd_name"
fi

mkdir "$work/index"
for package in "$feed"/*.ipk; do
	name=${package##*/}
	if [[ $name == archivczsk_*.ipk && $name != "$archiv_name" ]]; then
		continue
	fi
	if [[ $name == enigma2-plugin-extensions-csfd_*.ipk && $name != "$csfd_name" ]]; then
		continue
	fi
	ln -s "$package" "$work/index/$name"
done
(
	cd "$work/index"
	dpkg-scanpackages --type ipk . /dev/null |
		sed 's/^SHA256: /SHA256sum: /' |
		gzip -n > "$work/Packages.gz"
)
mv "$work/Packages.gz" "$feed/Packages.gz"
cp "$work/sources" "$repository/sources.txt"
