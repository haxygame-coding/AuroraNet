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
#
# Without an argument the latest snapshot is fetched and its date is read from the
# archives; with a date, that exact snapshot is requested and checked.
#
# A snapshot newer than the one the code points at also needs the two default
# archive names updated in management/server/geolocation/database.go and
# proxy/internal/geolocation/download.go, or AURORANET_GEOLITE_MMDB_URL and
# AURORANET_GEOLITE_CITY_CSV_URL pointed at the new files. The names to use are
# printed at the end.
#
# Requires: curl, tar, unzip, sha256sum and an authenticated gh.
set -euo pipefail

requested="${1:-}"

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
