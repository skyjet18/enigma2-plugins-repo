#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 4 ]; then
	echo "Usage: $0 <skin-source> <plugin-source> <archivczsk-source> <csfd-ipk>" >&2
	exit 1
fi

script="$(cd "$(dirname "$0")/.." && pwd)/.github/scripts/update-feed.sh"
downloader="$(cd "$(dirname "$0")/.." && pwd)/.github/scripts/download-csfd.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git clone -q --no-hardlinks "$1" "$work/skin"
git clone -q --no-hardlinks "$2" "$work/plugin"
mkdir -p "$work/repository" "$work/archiv/build/ipk"
cp "$3"/build/ipk/* "$work/archiv/build/ipk/"
csfd_name=${4##*/}
csfd_version=$(dpkg-deb -f "$4" Version)
csfd_digest=$(sha256sum < "$4" | cut -d ' ' -f 1)
mkdir "$work/bin"
cat > "$work/bin/curl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
while [ "$#" -gt 0 ]; do
	if [ "$1" = "--output" ]; then
		cp "$CSFD_TEST_IPK" "$2"
		exit 0
	fi
	shift
done
exit 1
EOF
chmod +x "$work/bin/curl"
jq -n --arg name "$csfd_name" --arg digest "sha256:$csfd_digest" \
	'{assets: [{name: $name, state: "uploaded", digest: $digest,
	browser_download_url: ("https://github.com/skyjet18/enigma2-plugin-extensions-csfd/releases/download/v1/" + $name)},
	{name: "package.deb", state: "uploaded"}]}' > "$work/release.json"
CSFD_TEST_IPK="$4" PATH="$work/bin:$PATH" bash "$downloader" "$work/release.json" "$work/csfd"
jq '.assets += [.assets[0]]' "$work/release.json" > "$work/ambiguous.json"
if CSFD_TEST_IPK="$4" PATH="$work/bin:$PATH" bash "$downloader" "$work/ambiguous.json" "$work/ambiguous"; then
	echo "Ambiguous CSFD release was accepted" >&2
	exit 1
fi
jq '.assets[0].digest = ("sha256:" + ("0" * 64))' "$work/release.json" > "$work/bad-digest.json"
if CSFD_TEST_IPK="$4" PATH="$work/bin:$PATH" bash "$downloader" "$work/bad-digest.json" "$work/bad-digest"; then
	echo "Incorrect CSFD checksum was accepted" >&2
	exit 1
fi
read -r archiv_version archiv_date <<< "$(python3 -c '
import sys
import xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
print(root.attrib["version"], root.attrib["date"])
' "$work/archiv/build/ipk/latest.xml")"
archiv_name="archivczsk_${archiv_version}-${archiv_date}.ipk"

build() {
	bash "$script" "$work/repository" "$work/skin" "$work/plugin" "$1" "$work/archiv" "$work/csfd"
}

check_package() {
	local package=$1 version=$2 file=$3 size hash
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
		' "$work/index"
	[ "$(dpkg-deb -f "$work/repository/feed/$file" Package)" = "$package" ]
}

check_index() {
	local version=$1 package
	gzip -dc "$work/repository/feed/Packages.gz" > "$work/index"
	[ "$(grep -c '^Package: ' "$work/index")" -eq 4 ]
	for package in enigma2-plugin-skins-plihd-fullnighthd enigma2-plugin-systemplugins-makemepli; do
		check_package "$package" "$version" "${package}_${version}_all.ipk"
	done
	check_package enigma2-plugin-extensions-archivczsk "$archiv_version" "$archiv_name"
	cmp "$work/archiv/build/ipk/$archiv_name" "$work/repository/feed/$archiv_name"
	check_package enigma2-plugin-extensions-csfd "$csfd_version" "$csfd_name"
	cmp "$work/csfd/$csfd_name" "$work/repository/feed/$csfd_name"
}

build 20261216.1
check_index 20261216.1
head -n 3 "$work/repository/sources.txt" > "$work/old-sources"
mv "$work/old-sources" "$work/repository/sources.txt"
rm "$work/repository/feed/$csfd_name"
build 20261216.2
check_index 20261216.1
[ ! -e "$work/repository/feed/enigma2-plugin-systemplugins-makemepli_20261216.2_all.ipk" ]
head -n 2 "$work/repository/sources.txt" > "$work/old-sources"
mv "$work/old-sources" "$work/repository/sources.txt"
rm "$work/repository/feed/$archiv_name"
build 20261216.2
check_index 20261216.1
[ ! -e "$work/repository/feed/enigma2-plugin-systemplugins-makemepli_20261216.2_all.ipk" ]
build 20261216.2

git -C "$work/skin" -c user.name=test -c user.email=test@example.invalid \
	commit -q --allow-empty -m "Test source update"
build 20261216.3
check_index 20261216.3
[ -f "$work/repository/feed/enigma2-plugin-systemplugins-makemepli_20261216.1_all.ipk" ]

git -C "$work/plugin" -c user.name=test -c user.email=test@example.invalid \
	commit -q --allow-empty -m "Test source update"
build 20261216.4
check_index 20261216.4

old_archiv_name=$archiv_name
archiv_date=20991231
archiv_name="archivczsk_${archiv_version}-${archiv_date}.ipk"
cp "$work/archiv/build/ipk/$old_archiv_name" "$work/archiv/build/ipk/$archiv_name"
sed -i 's/date="[0-9]\{8\}"/date="20991231"/' "$work/archiv/build/ipk/latest.xml"
build 20261216.5
check_index 20261216.4
[ -f "$work/repository/feed/$old_archiv_name" ]
[ ! -e "$work/repository/feed/enigma2-plugin-systemplugins-makemepli_20261216.5_all.ipk" ]

old_csfd_name=$csfd_name
csfd_name=enigma2-plugin-extensions-csfd_test-release_all.ipk
mv "$work/csfd/$old_csfd_name" "$work/csfd/$csfd_name"
build 20261216.6
check_index 20261216.4
[ -f "$work/repository/feed/$old_csfd_name" ]
[ ! -e "$work/repository/feed/enigma2-plugin-systemplugins-makemepli_20261216.6_all.ipk" ]

sed -i 's/^\([[:space:]]*version=\)"[^"]*"/\1"..\/invalid"/' "$work/archiv/build/ipk/latest.xml"
if build 20261216.7; then
	echo "Invalid release metadata was accepted" >&2
	exit 1
fi
check_package enigma2-plugin-extensions-archivczsk "$archiv_version" "$archiv_name"

echo "Feed integration tests passed."
