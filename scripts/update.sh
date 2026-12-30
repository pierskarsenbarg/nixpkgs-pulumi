#!/usr/bin/env bash
# Adds every published (non-draft, non-prerelease) Pulumi release missing from versions.json.
# Usage: scripts/update.sh [--since YYYY-MM-DD]   Prints the added versions, one per line.
# Exits 1 if it had to skip a release published more than 6 hours ago (assets should be up by then).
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

platforms="aarch64-darwin:darwin-arm64 x86_64-darwin:darwin-x64 aarch64-linux:linux-arm64 x86_64-linux:linux-x64"

releases=$(gh release list -R pulumi/pulumi --exclude-drafts --exclude-pre-releases \
  --limit "$limit" --json tagName,publishedAt \
  --jq ".[] | select(.publishedAt >= \"${since}\") | \"\\(.tagName) \\((now - (.publishedAt | fromdateiso8601)) > 21600)\"")

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
failed=0

skip() {
  echo "skipping ${tag}: $1" >&2
  [ "$stale" = false ] || failed=1
}

while read -r tag stale; do
  [ -n "$tag" ] || continue
  version=${tag#v}
  if ! [[ $version =~ ^3\.[0-9]+\.[0-9]+$ ]]; then
    skip "not a 3.x.y version"
    continue
  fi
  jq -e --arg v "$version" 'has($v)' "$versions_file" >/dev/null && continue

  url="https://github.com/pulumi/pulumi/releases/download/${tag}/pulumi-${version}-checksums.txt"
  if ! checksums=$(curl -fsSL "$url"); then
    skip "no checksums file yet"
    continue
  fi

  entry='{}'
  for pair in $platforms; do
    system=${pair%%:*}
    file="pulumi-${tag}-${pair#*:}.tar.gz"
    hex=$(awk -v f="$file" '$2 == f { print $1 }' <<<"$checksums")
    if [ -z "$hex" ]; then
      skip "${file} missing from checksums"
      continue 2
    fi
    sri=$(nix hash convert --hash-algo sha256 --to sri "$hex")
    entry=$(jq --arg s "$system" --arg h "$sri" '. + {($s): $h}' <<<"$entry")
  done

  jq -S --arg v "$version" --argjson e "$entry" '. + {($v): $e}' "$versions_file" >"$tmp"
  cp "$tmp" "$versions_file"
  echo "$version"
done <<<"$releases"

exit "$failed"
