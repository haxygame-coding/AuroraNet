# AuroraNet Guides

Practical documentation for installing, joining, and operating AuroraNet.
It describes version **0.71.6** (November 2026) and the
`haxygame-coding/AuroraNet` repository.

AuroraNet is a WireGuard-based overlay network: a management server
(distributed as Docker images) coordinates peers, which then talk directly
peer-to-peer or through a relay. The client is **command-line only**: no GUI is
shipped.

## Where to start

| Goal | Guide |
| --- | --- |
| Host the server (DNS, TLS, Docker, backups) | [Self-hosted server](01-server.md) |
| Install the client on Debian, Ubuntu, Arch, or another distribution | [Linux client](02-linux.md) |
| Install the client on Windows 10/11 | [Windows client](03-windows.md) |
| Enroll a machine in a network with a setup key | [Join a network](04-join-a-network.md) |
| Understand configuration files, variables, and options | [Client configuration](05-client-configuration.md) |
| Diagnose a problem | [Troubleshooting](06-troubleshooting.md) |

Typical path:

1. Install the server and create the first administrator account.
2. Create a **setup key** in the dashboard.
3. Install the client on the machine to connect.
4. Run `auroranet up` with the management URL and the setup key.
5. Check that the peer appears in the dashboard, then apply access policies.

## Supported platforms

| Platform | Architecture | Artifact |
| --- | --- | --- |
| Linux: Debian/Ubuntu | amd64 | `.deb` |
| Linux: Arch | x86_64 | `.pkg.tar.zst` |
| Linux: other distributions | amd64, arm64, 386 | `.tar.gz` |
| Windows 10/11 | x64 | `.msi` |
| Server | linux/amd64 | Docker images on GHCR |

The following are **not** supported: macOS, FreeBSD, Linux armv6/armv7, Windows
on ARM, and desktop graphical interfaces. The `install.sh` script explicitly
refuses those systems.

## Conventions used in these guides

- `<DOMAIN>`: the public name of the server, for example
  `vpn.example.com`.
- `<KEY>`: the setup key copied from the dashboard.
- Linux commands are run as `root` or prefixed with `sudo`.
- Windows commands are run in **administrator PowerShell**.
- The paths and service names listed match the official packages. If you
  installed the binary manually, adjust `/usr/local/bin`.

## Known caveats

- The Windows MSI is **not Authenticode-signed**: SmartScreen shows a warning.
  Verify the SHA-256 checksums and the release GPG signature.
- The client defaults to `https://api.aurora-net.org`. As long as that name does
  not resolve to your server, always pass `--management-url`.
- The `.tar.gz` client archives are produced by the release pipeline: check that
  they are present in the assets of the version you downloaded. The `.deb`,
  Arch package, and MSI for 0.71.6 are published.
- `release_files/install.sh` is legacy: on Debian/Ubuntu it still configures a
  `pkgs.netbird.io` repository and tries to install a UI that is no longer
  published. Prefer the release artifacts described in these guides.

## Related documentation

- [`packaging/README.md`](../../packaging/README.md): artifact matrix and
  installation summary.
- [`docs/agent-networks/`](../agent-networks/): how agent networks work.
- The dashboard also exposes **Setup Keys** and **Peers** pages, which remain
  the reference for the actual state of the network.
