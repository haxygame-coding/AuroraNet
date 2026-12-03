# This code is based on the auroranet-installer contribution by physk on GitHub.
# Source: https://github.com/physk/auroranet-installer
set -e

CONFIG_FOLDER="/etc/auroranet"
CONFIG_FILE="$CONFIG_FOLDER/install.conf"

OWNER="haxygame-coding"
REPO="AuroraNet"
CLI_APP="auroranet"
PACKAGE_MANAGER="bin"

# Set default variable
OS_NAME=""
OS_TYPE=""
ARCH="$(uname -m)"
INSTALL_DIR=""
SUDO=""
# curl protocol set for --proto / --proto-redir: https and nothing else, so no
# request and no redirect in a chain can fall back to plaintext.
PROTO_HTTPS="=https"


if command -v sudo > /dev/null && [ "$(id -u)" -ne 0 ]; then
    SUDO="sudo"
elif command -v doas > /dev/null && [ "$(id -u)" -ne 0 ]; then
    SUDO="doas"
fi

# Downloads are staged in a private directory instead of /tmp. Fixed names in a
# shared directory can collide with entries created there beforehand, and the
# paths staged here are consumed by the privileged install steps below.
NB_TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/auroranet.XXXXXXXXXX")" || {
    echo "Unable to create a temporary directory for the downloads"
    exit 1
}
trap 'rm -rf "$NB_TMPDIR"' EXIT

if [ -z ${AURORANET_RELEASE+x} ]; then
    AURORANET_RELEASE=latest
fi

TAG_NAME=""

get_release() {
    local RELEASE=$1
    if [ "$RELEASE" = "latest" ]; then
        local TAG="latest"
        # /releases/latest omits prereleases, and AuroraNet publishes its
        # releases as prereleases, so resolve the newest entry instead.
        local URL="https://api.github.com/repos/${OWNER}/${REPO}/releases?per_page=1"
    else
        local TAG="tags/${RELEASE}"
        local URL="https://api.github.com/repos/${OWNER}/${REPO}/releases/${TAG}"
    fi
	OUTPUT=""
    if [ -n "$GITHUB_TOKEN" ]; then
          OUTPUT=$(curl -H  "Authorization: token ${GITHUB_TOKEN}" -s "${URL}")
    else
          OUTPUT=$(curl -s "${URL}") 
    fi
	TAG_NAME=$(echo ${OUTPUT} |  grep -Eo '\"tag_name\":\s*\"v([0-9]+\.){2}[0-9]+\"' | tail -n 1)
	echo "${TAG_NAME}" | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+'
}

download_file() {
    local URL=$1 DEST=$2
    if [ -n "$GITHUB_TOKEN" ]; then
      curl -f -H  "Authorization: token ${GITHUB_TOKEN}" -L --proto "$PROTO_HTTPS" --proto-redir "$PROTO_HTTPS" -o "$DEST" "$URL"
    else
      curl -f -L --proto "$PROTO_HTTPS" --proto-redir "$PROTO_HTTPS" -o "$DEST" "$URL" || curl -f -L --proto "$PROTO_HTTPS" --proto-redir "$PROTO_HTTPS" -o "$DEST" --dns-servers 8.8.8.8 "$URL"
    fi
}

download_release_binary() {
    VERSION=$(get_release "$AURORANET_RELEASE")
    echo "Using the following tag name for binary installation: ${TAG_NAME}"
    BASE_URL="https://github.com/${OWNER}/${REPO}/releases/download"
    BINARY_BASE_NAME="${VERSION#v}_${OS_TYPE}_${ARCH}.tar.gz"
    BINARY_NAME="${CLI_APP}_${BINARY_BASE_NAME}"

    DOWNLOAD_URL="${BASE_URL}/${VERSION}/${BINARY_NAME}"

    echo "Installing ${CLI_APP} from $DOWNLOAD_URL"
    ARCHIVE_PATH="${NB_TMPDIR}/${BINARY_NAME}"
    if ! download_file "$DOWNLOAD_URL" "$ARCHIVE_PATH"; then
      echo "Unable to download ${BINARY_NAME} from ${DOWNLOAD_URL}" >&2
      echo "Check the assets published at https://github.com/${OWNER}/${REPO}/releases" >&2
      exit 1
    fi

    ${SUDO} mkdir -p "$INSTALL_DIR"
    tar -xzf "$ARCHIVE_PATH" -C "$NB_TMPDIR"
    ${SUDO} mv "${NB_TMPDIR}/${CLI_APP}" "$INSTALL_DIR/"
}

prepare_tun_module() {
  # Create the necessary file structure for /dev/net/tun
  if [ ! -c /dev/net/tun ]; then
    if [ ! -d /dev/net ]; then
      mkdir -m 755 /dev/net
    fi
    mknod /dev/net/tun c 10 200
    chmod 0755 /dev/net/tun
  fi

  # Load the tun module if not already loaded
  if ! lsmod | grep -q "^tun\s"; then
    insmod /lib/modules/tun.ko
  fi
}

install_native_binaries() {
    # Checks  for supported architecture
    case "$ARCH" in
        x86_64|amd64)
            ARCH="amd64"
        ;;
        i?86|x86)
            ARCH="386"
        ;;
        aarch64|arm64)
            ARCH="arm64"
        ;;
        *)
            echo "Architecture ${ARCH} not supported"
            exit 2
        ;;
    esac

    # download and copy binaries to INSTALL_DIR
    download_release_binary
}

install_auroranet() {
    if [ -x "$(command -v auroranet)" ]; then
      status_output="$(auroranet status 2>&1 || true)"

      if echo "$status_output" | grep -q 'failed to connect to daemon error: context deadline exceeded'; then
          echo "Warning: could not reach AuroraNet daemon (timeout), proceeding anyway"
      else
          if echo "$status_output" | grep -q 'Management: Connected' && \
              echo "$status_output" | grep -q 'Signal: Connected'; then
              echo "AuroraNet service is running, please stop it before proceeding"
              exit 1
          fi

          if [ -n "$status_output" ]; then
              echo "AuroraNet seems to be installed already, please remove it before proceeding"
              exit 1
          fi
      fi
    fi

    install_native_binaries

    if [ "$OS_NAME" = "synology" ]; then
        prepare_tun_module
    fi

    # Add package manager to config
    ${SUDO} mkdir -p "$CONFIG_FOLDER"
    echo "package_manager=$PACKAGE_MANAGER" | ${SUDO} tee "$CONFIG_FILE" > /dev/null

    # Load and start auroranet service
    if ! ${SUDO} auroranet service install 2>&1; then
        echo "AuroraNet service has already been loaded"
    fi
    if ! ${SUDO} auroranet service start 2>&1; then
        echo "AuroraNet service has already been started"
    fi


    echo "Installation has been finished. To connect, you need to run AuroraNet by executing the following command:"
    echo ""
    echo "auroranet up"
}

version_greater_equal() {
    printf '%s\n%s\n' "$2" "$1" | sort -V -c
}

is_bin_package_manager() {
  if ${SUDO} test -f "$1" && ${SUDO} grep -q "package_manager=bin" "$1" ; then
    return 0
  else
    return 1
  fi
}

stop_running_auroranet_ui() {
  NB_UI_PROC=$(ps -ef | grep "[a]uroranet-ui" | awk '{print $2}')
  if [ -n "$NB_UI_PROC" ]; then
    echo "AuroraNet UI is running with PID $NB_UI_PROC. Stopping it..."
    kill -9 "$NB_UI_PROC"
  fi
}

update_auroranet() {
  if is_bin_package_manager "$CONFIG_FILE"; then
    latest_release=$(get_release "latest")
    latest_version=${latest_release#v}
    installed_version=$(auroranet version)

    if [ "$latest_version" = "$installed_version" ]; then
      echo "Installed AuroraNet version ($installed_version) is up-to-date"
      exit 0
    fi

    if version_greater_equal "$latest_version" "$installed_version"; then
      echo "AuroraNet new version ($latest_version) available. Updating..."
      echo ""
      echo "Initiating AuroraNet update. This will stop the auroranet service and restart it after the update"

      ${SUDO} auroranet service stop || true
      ${SUDO} auroranet service uninstall || true
      stop_running_auroranet_ui
      install_native_binaries

      ${SUDO} auroranet service install
      ${SUDO} auroranet service start
    fi
  else
     echo "AuroraNet installation was done using a package manager. Please use your system's package manager to update"
  fi
}

# Identify OS name
if type uname >/dev/null 2>&1; then
	case "$(uname)" in
        Linux)
          OS_TYPE="linux"
          UNAME_OUTPUT="$(uname -a)"
          if echo "$UNAME_OUTPUT" | grep -qi "synology"; then
            OS_NAME="synology"
            INSTALL_DIR="/usr/local/bin"
          else
            if [ ! -f /etc/os-release ]; then
              echo "Unable to determine OS type from /etc/os-release"
              exit 1
            fi

            OS_NAME="$(. /etc/os-release && echo "$ID")"

            # NixOS installs nothing under /usr, and no Nix package is published,
            # so the release archive is the only way in.
            if [ "$OS_NAME" = "nixos" ]; then
              echo "AuroraNet is not packaged for NixOS." >&2
              echo "Install it from https://github.com/${OWNER}/${REPO}/releases instead." >&2
              exit 1
            fi

            INSTALL_DIR="/usr/bin"
          fi
		;;
        Darwin)
            echo "macOS is not supported. Use Linux (Arch, Debian, Ubuntu) or Windows." >&2
            exit 1
            ;;
        *)
            echo "$(uname) is not supported. Use Linux (Arch, Debian, Ubuntu) or Windows." >&2
            exit 1
            ;;
	esac
fi

UPDATE_FLAG=$1

if [ "${UPDATE_AURORANET}-x" = "true-x" ]; then
  UPDATE_FLAG="--update"
fi

case "$UPDATE_FLAG" in
    --update)
      update_auroranet
    ;;
    *)
      install_auroranet
    ;;
esac
