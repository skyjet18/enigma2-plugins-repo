#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 2 ]; then
	echo "Usage: $0 <skin-source> <plugin-source>" >&2
	exit 1
fi

script="$(cd "$(dirname "$0")/.." && pwd)/.github/scripts/update-feed.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git clone -q --no-hardlinks "$1" "$work/skin"
git clone -q --no-hardlinks "$2" "$work/plugin"
mkdir "$work/repository"

build() {
	bash "$script" "$work/repository" "$work/skin" "$work/plugin" "$1"
}

check_index() {
	local version=$1 index="$work/index" package file size hash
	gzip -dc "$work/repository/feed/Packages.gz" > "$index"
	[ "$(grep -c '^Package: ' "$index")" -eq 2 ]
	for package in enigma2-plugin-skins-plihd-fullnighthd enigma2-plugin-systemplugins-makemepli; do
		file="${package}_${version}_all.ipk"
		size=$(stat -c %s "$work/repository/feed/$file")
		hash=$(sha256sum "$work/repository/feed/$file" | cut -d ' ' -f 1)
		awk -v name="$package" -v version="$version" -v file="$file" \
			-v size="$size" -v hash="$hash" '
			BEGIN { RS = ""; FS = "\n"; found = 0 }
			{
				delete fields
				for (i = 1; i <= NF; i++) {
					split($i, field, ": ")
					fields[field[1]] = field[2]
				}
				if (fields["Package"] == name) {
					if (fields["Version"] != version ||
						fields["Filename"] != "./" file ||
						fields["Size"] != size ||
						fields["SHA256sum"] != hash)
						exit 1
					found = 1
				}
			}
			END { if (!found) exit 1 }
		' "$index"
		[ "$(dpkg-deb -f "$work/repository/feed/$file" Package)" = "$package" ]
	done
}

build 20261216.1
check_index 20261216.1
build 20261216.2
[ ! -e "$work/repository/feed/enigma2-plugin-systemplugins-makemepli_20261216.2_all.ipk" ]

git -C "$work/skin" -c user.name=test -c user.email=test@example.invalid \
	commit -q --allow-empty -m "Test source update"
build 20261216.3
check_index 20261216.3
[ -f "$work/repository/feed/enigma2-plugin-systemplugins-makemepli_20261216.1_all.ipk" ]

git -C "$work/plugin" -c user.name=test -c user.email=test@example.invalid \
	commit -q --allow-empty -m "Test source update"
build 20261216.4
check_index 20261216.4

echo "Feed integration tests passed."
