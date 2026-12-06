#!/usr/bin/env bash
# shellcheck disable=SC2034  # the variables are read by the sourcing script.
# Maps a release version to the spelling each package format accepts.
#
# The tag is the version, but a release candidate cannot be written the same way
# everywhere. Sourced by packaging/build-release.sh and the release workflow so
# both produce identical package versions.
#
# Usage: map_version 0.73.0-rc.1
# Sets: DEB_VERSION, ARCH_VERSION, MSI_VERSION.

map_version() {
  local version="${1:?map_version needs a version}"
  DEB_VERSION="$version"
  ARCH_VERSION="$version"
  MSI_VERSION="$version"

  if [[ "$version" =~ ^([0-9]+\.[0-9]+\.[0-9]+)-rc\.([0-9]+)$ ]]; then
    local base="${BASH_REMATCH[1]}" rc="${BASH_REMATCH[2]}"
    # Debian sorts ~ before the empty string, so the final release wins.
    DEB_VERSION="${base}~rc.${rc}"
    # Arch pkgver cannot contain a hyphen.
    ARCH_VERSION="${base}.rc.${rc}"
    # WiX only accepts a numeric version.
    MSI_VERSION="${base}.${rc}"
  fi
}
