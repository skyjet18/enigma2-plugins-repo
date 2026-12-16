#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 2 ]; then
	echo "Usage: $0 <release-json> <output-directory>" >&2
	exit 1
fi

asset=$(jq -er '
	[.assets[] | select(.state == "uploaded" and
		(.name | test("^enigma2-plugin-extensions-csfd_[A-Za-z0-9._+~-]+\\.ipk$")))] |
	if length != 1 then error("Expected exactly one CSFD IPK release asset") else .[0] end |
	if (.browser_download_url | test("^https://github\\.com/skyjet18/enigma2-plugin-extensions-csfd/releases/download/[^[:space:]]+$")) and
		(.digest == null or (.digest | test("^sha256:[0-9a-f]{64}$"))) then
		[.name, .browser_download_url, (.digest // "")] | @tsv
	else error("Invalid CSFD release asset metadata") end
' "$1")
IFS=$'\t' read -r name url digest <<< "$asset"
mkdir -p "$2"
curl --fail --location --retry 3 --silent --show-error "$url" --output "$2/$name"
if [ -n "$digest" ]; then
	printf '%s  %s\n' "${digest#sha256:}" "$2/$name" | sha256sum --check
else
	echo "CSFD release has no upstream digest; recording the downloaded checksum." >&2
fi
