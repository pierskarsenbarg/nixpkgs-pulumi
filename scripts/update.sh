#!/usr/bin/env bash
# Adds every published (non-draft, non-prerelease) Pulumi release missing from versions.json.
# Usage: scripts/update.sh [--since YYYY-MM-DD]   Prints the added versions, one per line.
set -euo pipefail

cd "$(dirname "$0")/.."
versions_file=versions.json
since=""
limit=20

while [ $# -gt 0 ]; do
  case "$1" in
    --since)
      since="$2"
      limit=1000
      shift 2
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

[ -f "$versions_file" ] || echo '{}' >"$versions_file"

platforms="aarch64-darwin:darwin-arm64 x86_64-darwin:darwin-x64 aarch64-linux:linux-arm64 x86_64-linux:linux-x64"

releases=$(gh release list -R pulumi/pulumi --exclude-drafts --exclude-pre-releases \
  --limit "$limit" --json tagName,publishedAt \
  --jq ".[] | select(.publishedAt >= \"${since}\") | .tagName")

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

for tag in $releases; do
  version=${tag#v}
  [[ $version =~ ^3\.[0-9]+\.[0-9]+$ ]] || continue
  jq -e --arg v "$version" 'has($v)' "$versions_file" >/dev/null && continue

  url="https://github.com/pulumi/pulumi/releases/download/${tag}/pulumi-${version}-checksums.txt"
  if ! checksums=$(curl -fsSL "$url"); then
    echo "skipping ${version}: no checksums file yet" >&2
    continue
  fi

  entry='{}'
  for pair in $platforms; do
    system=${pair%%:*}
    file="pulumi-${tag}-${pair#*:}.tar.gz"
    hex=$(awk -v f="$file" '$2 == f { print $1 }' <<<"$checksums")
    if [ -z "$hex" ]; then
      echo "skipping ${version}: ${file} missing from checksums" >&2
      continue 2
    fi
    sri=$(nix hash convert --hash-algo sha256 --to sri "$hex")
    entry=$(jq --arg s "$system" --arg h "$sri" '. + {($s): $h}' <<<"$entry")
  done

  jq -S --arg v "$version" --argjson e "$entry" '. + {($v): $e}' "$versions_file" >"$tmp"
  cp "$tmp" "$versions_file"
  echo "$version"
done
