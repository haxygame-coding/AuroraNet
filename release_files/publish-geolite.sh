#!/usr/bin/env bash
# Publishes the MaxMind GeoLite2 City snapshots as assets of the AuroraNet
# "geolite-<year>-<month>" release, which is where the management and the proxy
# download them from by default.
#
# The release is marked prerelease on purpose: GitHub then keeps returning the
# application release from /releases/latest, so the client update check keeps
# seeing the application version and not a data snapshot tag.
#
# The MaxMind download API wants the account ID and a licence key in HTTP basic
# auth; the deprecated /app/geoip_download?license_key=... endpoint answers 401.
#
# Usage:
#   MAXMIND_ACCOUNT_ID=... MAXMIND_LICENSE_KEY=... ./release_files/publish-geolite.sh
#   MAXMIND_ACCOUNT_ID=... MAXMIND_LICENSE_KEY=... ./release_files/publish-geolite.sh 20261204
#   MAXMIND_ACCOUNT_ID=... MAXMIND_LICENSE_KEY=... ./release_files/publish-geolite.sh --update-code
#
# Without an argument the latest snapshot is fetched and its date is read from the
# archives; with a date, that exact snapshot is requested and checked.
#
# --update-code also rewrites the default archive URLs in
# management/server/geolocation/database.go and proxy/internal/geolocation/download.go,
# so a fresh installation downloads the snapshot just published. AURORANET_GEOLITE_MMDB_URL
# and AURORANET_GEOLITE_CITY_CSV_URL still override those defaults.
#
# .github/workflows/geolite.yml runs this monthly with --update-code, reading the
# MaxMind values from the MAXMIND_ACCOUNT_ID and MAXMIND_LICENSE_KEY secrets.
#
# Requires: curl, tar, unzip, sha256sum and an authenticated gh.
set -euo pipefail

requested=""
update_code=false

for arg in "$@"; do
  case "$arg" in
    --update-code) update_code=true ;;
    -*) echo "unknown option: $arg" >&2; exit 2 ;;
    *) requested="$arg" ;;
  esac
done

: "${MAXMIND_ACCOUNT_ID:?export MAXMIND_ACCOUNT_ID with the MaxMind account ID}"
: "${MAXMIND_LICENSE_KEY:?export MAXMIND_LICENSE_KEY with a MaxMind licence key}"

repo="haxygame-coding/AuroraNet"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

fetch() { # edition suffix destination
  url="https://download.maxmind.com/geoip/databases/$1/download?suffix=$2"
  if [ -n "$requested" ]; then
    url="${url}&date=${requested}"
  fi
  curl -fsSL --retry 2 -u "${MAXMIND_ACCOUNT_ID}:${MAXMIND_LICENSE_KEY}" -o "$3" "$url"
}

archive_date() { # archive -> the YYYYMMDD found in its first entry
  case "$1" in
    *.zip) unzip -Z1 "$1" | sed -n '1p' ;;
    *) tar -tzf "$1" | sed -n '1p' ;;
  esac | grep -oE '[0-9]{8}' | sed -n '1p'
}

rewrite_default_url() { # file pattern replacement
  if [ ! -f "$1" ]; then
    echo "missing $1" >&2
    exit 1
  fi
  sed -E "s#$2#$3#" "$1" > "$1.geolite.tmp"
  # A snapshot that did not move leaves the URL as it is, which is not an error.
  if ! grep -qF "$3" "$1.geolite.tmp"; then
    rm -f "$1.geolite.tmp"
    echo "no default GeoLite2 URL matching $2 in $1" >&2
    exit 1
  fi
  mv "$1.geolite.tmp" "$1"
}

update_code_defaults() { # tag mmdb csv
  root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  mmdb_pattern='releases/download/geolite-[0-9]{4}-[0-9]{2}/GeoLite2-City_[0-9]{8}\.tar\.gz'
  csv_pattern='releases/download/geolite-[0-9]{4}-[0-9]{2}/GeoLite2-City-CSV_[0-9]{8}\.zip'

  rewrite_default_url "$root/management/server/geolocation/database.go" "$mmdb_pattern" \
    "releases/download/$1/$2"
  rewrite_default_url "$root/management/server/geolocation/database.go" "$csv_pattern" \
    "releases/download/$1/$3"
  rewrite_default_url "$root/proxy/internal/geolocation/download.go" "$mmdb_pattern" \
    "releases/download/$1/$2"

  echo "default archive URLs now point at $1"
}

echo "downloading GeoLite2-City"
fetch GeoLite2-City tar.gz "$work/city.tar.gz"
echo "downloading GeoLite2-City-CSV"
fetch GeoLite2-City-CSV zip "$work/city-csv.zip"

snapshot="$(archive_date "$work/city.tar.gz" || true)"
csv_snapshot="$(archive_date "$work/city-csv.zip" || true)"
if [ -z "$snapshot" ] || [ -z "$csv_snapshot" ]; then
  echo "could not read the snapshot date from the downloaded archives" >&2
  exit 1
fi
if [ "$snapshot" != "$csv_snapshot" ]; then
  echo "the MMDB archive holds $snapshot but the CSV archive holds $csv_snapshot" >&2
  exit 1
fi
if [ -n "$requested" ] && [ "$snapshot" != "$requested" ]; then
  echo "asked for $requested but MaxMind served $snapshot" >&2
  exit 1
fi

tag="geolite-${snapshot:0:4}-${snapshot:4:2}"
mmdb="GeoLite2-City_${snapshot}.tar.gz"
csv="GeoLite2-City-CSV_${snapshot}.zip"

mv "$work/city.tar.gz" "$work/$mmdb"
mv "$work/city-csv.zip" "$work/$csv"

(cd "$work" && sha256sum "$mmdb" > "$mmdb.sha256" && sha256sum "$csv" > "$csv.sha256")

if gh release view "$tag" --repo "$repo" >/dev/null 2>&1; then
  echo "release $tag already exists, replacing the assets"
else
  gh release create "$tag" --repo "$repo" --prerelease \
    --title "GeoLite2 snapshots ${snapshot}" \
    --notes "MaxMind GeoLite2 City snapshots read by the management and proxy geolocation downloader."
fi

gh release upload "$tag" --repo "$repo" --clobber \
  "$work/$mmdb" "$work/$mmdb.sha256" "$work/$csv" "$work/$csv.sha256"

echo "published $tag"
echo "default assets:"
echo "  https://github.com/${repo}/releases/download/${tag}/${mmdb}"
echo "  https://github.com/${repo}/releases/download/${tag}/${csv}"

if [ "$update_code" = true ]; then
  update_code_defaults "$tag" "$mmdb" "$csv"
fi
