# Linux client

The AuroraNet client installs an `auroranet` binary, a local daemon, and, through
the package, a systemd service. There is no graphical interface.

## Covered platforms

| Distribution | Architecture | Artifact |
| --- | --- | --- |
| Debian / Ubuntu | amd64 | `auroranet_<VERSION>_amd64.deb` |
| Arch Linux | x86_64 | `auroranet-<VERSION>-1-x86_64.pkg.tar.zst` |
| Other distributions | amd64, arm64, 386 | `auroranet_<VERSION>_linux_<ARCH>.tar.gz` |

macOS, FreeBSD, and Linux armv6/armv7 are not supported.

## Prerequisites

- A kernel with TUN enabled (`/dev/net/tun`).
- systemd for the service (or run the daemon manually).
- `root` / `sudo` access.
- Outbound network access to the server on **443/tcp** and **3478/udp**.

Check TUN:

```bash
ls -l /dev/net/tun
```

If the file does not exist, load the module:

```bash
sudo modprobe tun
```

## Installation

### Debian / Ubuntu

Download the `.deb` from the GitHub release, then:

```bash
sudo apt install ./auroranet_0.71.6_amd64.deb
```

The post-install script registers and starts the `auroranet` service.

### Arch Linux

```bash
sudo pacman -U auroranet-0.71.6-1-x86_64.pkg.tar.zst
```

The `post_install` hook installs and starts the service.

### Binary archive (other distributions)

```bash
tar -xzf auroranet_0.71.6_linux_amd64.tar.gz
sudo install -m 0755 auroranet /usr/local/bin/auroranet
sudo auroranet service install
sudo auroranet service start
```

Replace `amd64` with `arm64` or `386` for the target machine. The `.tar.gz`
archives are produced by the release pipeline: if they are missing from the
assets of the version you want, use the `.deb`, the Arch package, or wait for the
next release.

> **Legacy `install.sh` script**: on Debian/Ubuntu it still adds the
> `pkgs.netbird.io` repository and tries to install a UI that is no longer
> published. Prefer the artifacts above. If you really need it, force the binary
> install and disable the UI:
> `USE_BIN_INSTALL=true SKIP_UI_APP=true ... ./install.sh`.

## Verify the installation

```bash
auroranet version
systemctl status auroranet
```

Default locations:

| Item | Path |
| --- | --- |
| Binary | `/usr/bin/auroranet` (package) or `/usr/local/bin/auroranet` |
| Configuration | `/etc/auroranet/config.json` |
| Logs | `/var/log/auroranet/client.log` |
| Daemon socket | `/var/run/auroranet.sock` |
| Service | `auroranet.service` |

The service is of type `simple` and restarts on failure
(`Restart=on-failure`). Its unit is provided in
`release_files/systemd/auroranet@.service` for multi-profile installations.

## Join a network

```bash
sudo auroranet up \
  --management-url https://vpn.example.com \
  --setup-key <KEY>
```

`--management-url` is required as long as the compiled default
(`https://api.aurora-net.org`) does not point to your server.

Useful variants:

```bash
# Custom hostname
sudo auroranet up -m https://vpn.example.com -k <KEY> --hostname web-server

# Key read from a file (keeps it out of shell history)
sudo auroranet up -m https://vpn.example.com --setup-key-file /root/aurora.key

# Browser SSO login, no setup key
sudo auroranet up -m https://vpn.example.com

# Machine without a browser or display
sudo auroranet up -m https://vpn.example.com --no-browser
# or print a QR code to scan
sudo auroranet up -m https://vpn.example.com --qr
```

The enrollment process is detailed in
[Join a network](04-join-a-network.md).

## Status and diagnostics

```bash
auroranet status              # management / signal / peers summary
auroranet status -d           # detailed output
auroranet status -j           # JSON
auroranet status --check ready
auroranet networks            # networks and routes advertised by the server
```

`auroranet status --check ready` exits with code 0 when the peer is ready, which
is convenient in scripts and health checks.

Logs:

```bash
sudo journalctl -u auroranet -f
sudo tail -f /var/log/auroranet/client.log
```

## Manage the service

```bash
sudo systemctl start auroranet
sudo systemctl stop auroranet
sudo systemctl restart auroranet
sudo systemctl disable auroranet
sudo auroranet service status
```

The daemon keeps its configuration and reconnects at startup. To prevent
automatic reconnection, use `--disable-auto-connect` during `up`, or
`auroranet down`.

## Update

- **Debian/Ubuntu**: download the new `.deb`, then
  `sudo apt install ./auroranet_<VERSION>_amd64.deb`.
- **Arch**: `sudo pacman -U auroranet-<VERSION>-1-x86_64.pkg.tar.zst`.
- **Archive**: replace the binary, then `sudo auroranet service restart`.

After updating, check `auroranet version` and `auroranet status`.

## Uninstall

```bash
# Debian / Ubuntu
sudo apt remove auroranet

# Arch
sudo pacman -R auroranet

# Binary archive
sudo auroranet service stop
sudo auroranet service uninstall
sudo rm /usr/local/bin/auroranet
```

Configuration and logs may remain in `/etc/auroranet` and `/var/log/auroranet`.
Delete them manually if you do not want to reuse them.

## Special cases

- **Headless server**: everything works over SSH; use `--no-browser` or `--qr`
  for SSO.
- **Multiple networks**: profiles keep several configurations
  (`auroranet profile --help`).
- **WireGuard port already in use**: change the local port with
  `--wireguard-port`.
- **MTU / PMTU**: if some TCP streams stall, try `--mtu 1280`.
- **System DNS**: AuroraNet may change name resolution; on conflicts, see
  [Troubleshooting](06-troubleshooting.md).

For detailed options, see
[Client configuration](05-client-configuration.md).
