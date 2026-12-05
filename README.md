<div align="center">
  <img width="234" src="docs/media/logo-full.png" alt="AuroraNet logo"/>
</div>

<h1 align="center">AuroraNet</h1>

<p align="center">
  <a href="https://github.com/haxygame-coding/AuroraNet/releases"><img src="https://img.shields.io/github/v/release/haxygame-coding/AuroraNet?display_name=tag" alt="Latest release"/></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-blue" alt="License"/></a>
</p>

AuroraNet is a self-hosted private mesh network. Every machine runs a small
agent that keeps an encrypted WireGuard tunnel to the other peers, while a
management server you control holds the network state, the peer addresses and
the access policies. Peers connect directly whenever NAT traversal succeeds, and
fall back to a relay when it does not.

Because the control plane runs on your own hardware, there is no vendor account
and no traffic through a third party. The server is distributed as Docker
images, and the client is a command-line tool: there is no graphical interface.

## Requirements

- A Linux **amd64** host for the server (Debian 12/13 or Ubuntu 22.04/24.04
  recommended).
- Docker Engine with the Compose plugin (`docker compose version`).
- A public domain name pointing at that host.
- Inbound TCP **80**, TCP **443** and UDP **3478** reachable from the Internet.
- `sudo` access: the installer drives Docker and writes the server
  configuration.

## Install the server

Run this on the machine that will host the network, from an empty directory. The
script writes `docker-compose.yml` and its configuration into the current
directory.

```bash
mkdir -p ~/auroranet && cd ~/auroranet
curl -fsSL https://raw.githubusercontent.com/haxygame-coding/AuroraNet/main/infrastructure_files/getting-started.sh | sudo \
  AURORANET_DOMAIN=vpn.example.com \
  AURORANET_EMAIL=you@example.com \
  AURORANET_NON_INTERACTIVE=true \
  bash
```

**The install fails unless both placeholders are replaced.** `vpn.example.com`
must already resolve to the host, and `you@example.com` must be a real mailbox:
it receives Let's Encrypt expiry notices. With the placeholders left in, no
certificate is issued and the dashboard stays unreachable. Remove
`AURORANET_NON_INTERACTIVE=true` to have the script prompt for both values
instead. To read the script before running it, download it with `curl -fsSLO`
and open it.

The installer brings up Traefik, the dashboard and the management server, and
obtains a TLS certificate. When it finishes, open `https://vpn.example.com`. The
first account created there becomes the administrator.

If the host is behind NAT, also pass `AURORANET_TURN_EXTERNAL_IP=<public ip>`.
The full variable list, the external reverse proxy options, backup and update
procedures are in the [self-hosted server guide](docs/guides/01-server.md).

## Install the client

The client ships as a system package, so pick the one for the machine you are
enrolling.

**Debian / Ubuntu (amd64)**

```bash
curl -fsSLO https://github.com/haxygame-coding/AuroraNet/releases/download/v0.72.6/auroranet_0.72.6_amd64.deb
sudo apt install ./auroranet_0.72.6_amd64.deb
```

**Arch Linux (x86_64)**

```bash
sudo pacman -U https://github.com/haxygame-coding/AuroraNet/releases/download/v0.72.6/auroranet-0.72.6-1-x86_64.pkg.tar.zst
```

**Other Linux distributions (amd64, 386)**

```bash
curl -fsSL https://github.com/haxygame-coding/AuroraNet/releases/download/v0.72.6/auroranet_0.72.6_linux_amd64.tar.gz \
  | sudo tar -xz -C /usr/local/bin auroranet
sudo auroranet service install && sudo auroranet service start
```

**Windows 10/11 (x64)**

Download `auroranet_0.72.6_windows_amd64.msi` from the
[releases page](https://github.com/haxygame-coding/AuroraNet/releases). The MSI
is not Authenticode-signed, so SmartScreen shows a warning: verify the SHA-256
checksum against `SHA256SUMS` before installing.

## Join a network

Create a **setup key** in the dashboard under **Setup Keys**, then enroll the
machine:

```bash
sudo auroranet up \
  --management-url https://vpn.example.com \
  --setup-key <KEY>
```

The server installer cannot join a network: the server is the network, and a
device needs a key that only exists after the dashboard is reachable. Once you
hold that key, installing and joining are one command on the target machine:

```bash
curl -fsSLO https://github.com/haxygame-coding/AuroraNet/releases/download/v0.72.6/auroranet_0.72.6_amd64.deb \
  && sudo apt install -y ./auroranet_0.72.6_amd64.deb \
  && sudo auroranet up --management-url https://vpn.example.com --setup-key <KEY>
```

`--management-url` is required: a fresh profile has no default management URL,
because a compiled-in one would point every deployment at somebody else's
server. To keep the key out
of your shell history, write it to a root-only file and pass
`--setup-key-file /root/aurora.key`. Without a key, `auroranet up` starts a
browser SSO login instead.

Check the result:

```bash
auroranet status
auroranet status --check ready   # exits 0 when the peer is ready
```

The peer should now appear in the dashboard with a `100.x.y.z` overlay address,
and its name should resolve through the internal DNS domain
(`auroranet.selfhosted` by default).

## How it works

| Component | Role |
| --- | --- |
| [Agent](client/) | Runs on every machine as a privileged daemon. Manages the overlay interface, routes, firewall rules and DNS. |
| [Management](management/) | Control plane and REST/gRPC API. Holds accounts, peers, groups, policies, setup keys and settings. |
| [Dashboard](https://github.com/haxygame-coding/auroranet-dashboard) | The web UI served in front of the management API. |
| [Signal](signal/) | Brokers peer handshakes, exchanging connection candidates end to end encrypted. |
| [Relay](relay/) | Carries traffic when a direct peer-to-peer tunnel is impossible, such as behind carrier-grade NAT. |

Peers discover connection candidates with ICE and STUN, negotiate through the
signal service, and then talk directly. Only when that fails does the traffic go
through the relay.

## Supported platforms

| Platform | Architecture | Artifact |
| --- | --- | --- |
| Linux: Debian / Ubuntu | amd64 | `.deb` |
| Linux: Arch | x86_64 | `.pkg.tar.zst` |
| Linux: other distributions | amd64, 386 | `.tar.gz` |
| Windows 10/11 | x64 | `.msi` |
| Server | linux/amd64 | Docker images on GHCR |

ARM is not supported, on the server or the client. macOS, FreeBSD, armv6/armv7
Linux and Windows on ARM are unsupported too.

## Documentation

- [Guides](docs/guides/README.md): server installation, Linux and Windows
  clients, joining a network, client configuration, troubleshooting.
- [Packaging](packaging/README.md): the artifact matrix and install summary.
- [Agent networks](docs/agent-networks/): running identity-aware access for AI
  agents on top of the overlay.

`release_files/install.sh` is legacy. On Debian and Ubuntu it still configures a
`pkgs.netbird.io` repository and tries to install a UI that is no longer
published. Use the release artifacts above.

## Updating

Server, from the directory that holds the compose file:

```bash
docker compose pull
docker compose up -d
docker compose ps
```

Client: install the new package the same way as the first time, then check
`auroranet version` and `auroranet status`. Pin explicit image tags in
`docker-compose.yml` rather than running `latest` in production, and take a
backup before every upgrade.

## Reporting a security issue

Do not open a public issue. Report security issues privately to the project
maintainers.

## License

This repository is licensed under the Apache License 2.0, which applies to all
parts of it except the `management/`, `signal/`, `relay/`, `proxy/`,
`combined/` and `tools/idp-migrate/` directories. Those are licensed under the
GNU Affero General Public License v3.0. See [LICENSE](LICENSE) and the license
file inside each of those directories.

_WireGuard_ and the _WireGuard_ logo are [registered
trademarks](https://www.wireguard.com/trademark-policy/) of Jason A. Donenfeld.
AuroraNet is an independent project and is not affiliated with or endorsed by
the WireGuard project.

## Geolocation data

The country and city data behind geolocation policies comes from
[GeoLite2](https://dev.maxmind.com/geoip/geolite2-free-geolocation-data) by
[MaxMind](https://www.maxmind.com). GeoLite2 data is licensed under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The snapshots
served with the AuroraNet releases are redistributed unchanged under the same
license; a deployment may also download them straight from MaxMind or point
`AURORANET_GEOLITE_MMDB_URL` and `AURORANET_GEOLITE_CITY_CSV_URL` at a mirror.
