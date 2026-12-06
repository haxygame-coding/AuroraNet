# Troubleshooting

This guide covers the most common failures. Start by identifying the layer
involved: DNS/TLS, server, local daemon, enrollment, then peer connectivity.

## Quick triage

| Symptom | Layer | First check |
| --- | --- | --- |
| `curl: (6) Could not resolve host` | DNS | `dig +short <DOMAIN>` |
| `curl: (7) Connection refused` | ports / server stopped | `docker compose ps`, firewall |
| invalid or expired certificate | TLS / ACME | Traefik logs, port 80 |
| `failed to connect to daemon` | local daemon | `systemctl status auroranet` |
| `context deadline exceeded` | management unreachable | `curl -I https://<DOMAIN>` |
| `setup key is invalid` | enrollment | revoked/expired key |
| peer `Connected` but ping fails | policies / routes | dashboard, `auroranet networks` |
| slow or unstable connection | NAT / relay | `auroranet status -d` |

## Server

### The domain does not resolve

```bash
dig +short vpn.example.com
```

- Check the `A` record (and `AAAA` if IPv6).
- On Cloudflare, disable the proxy (grey cloud).
- Wait for DNS propagation (TTL).

### Port 80 or 443 is closed

```bash
sudo ss -lntp | grep -E ':80|:443'
curl -I http://vpn.example.com
```

Open the ports in the host firewall **and** at the cloud provider (security
group / network firewall).

### The certificate is not issued

```bash
cd ~/auroranet
sudo docker compose logs --tail=200 auroranet-traefik
```

Common causes:

- port 80 unreachable from the Internet;
- Cloudflare proxy enabled;
- misspelled domain or a domain pointing elsewhere;
- Let's Encrypt rate limit reached (retry later).

### The dashboard responds but the API / signal does not

Check that the domain routing covers `/api`, `/oauth2`, `/relay`,
`/ws-proxy/`, and the gRPC paths. With the built-in Traefik this is automatic;
with an external reverse proxy, compare your configuration with the generated
files (`nginx-auroranet.conf`, `caddyfile-auroranet.txt`,
`npm-advanced-config.txt`).

### Containers restart in a loop

```bash
sudo docker compose ps
sudo docker compose logs --tail=200 auroranet-server
sudo docker compose logs --tail=200 auroranet-dashboard
```

Check file permissions (`config.yaml` readable by the container), the validity
of `config.yaml`, and disk space (`df -h`).

### Peers connect but traffic is slow

- Check that **3478/udp** is open: without STUN/TURN, peers fall back to the
  relay.
- Behind NAT, set `AURORANET_TURN_EXTERNAL_IP`.
- `auroranet status -d` reports whether the connection is `P2P` or `Relayed`.

## Linux

### The service does not start

```bash
systemctl status auroranet
sudo journalctl -u auroranet -n 100 --no-pager
```

Common causes: missing binary, unreadable configuration, port already in use,
TUN interface unavailable.

### `failed to connect to daemon`

The service is stopped or the socket changed:

```bash
sudo systemctl start auroranet
ls -l /var/run/auroranet.sock
```

If you changed `--daemon-addr` or the service name, use the same value for the
CLI.

### `/dev/net/tun` is missing

```bash
sudo modprobe tun
ls -l /dev/net/tun
```

In a container, add `--device /dev/net/tun --cap-add NET_ADMIN`.

### DNS conflict

If Internet resolution breaks after `auroranet up`:

```bash
resolvectl status
cat /etc/resolv.conf
```

Stop the client (`auroranet down`) to confirm the cause, then check the profile
and server DNS options.

### WireGuard port already in use

```bash
sudo ss -lunp | grep 51820
```

Change the local port:

```bash
sudo auroranet up ... --wireguard-port 51821
```

### MTU / packet loss

If small packets pass but large ones do not (SSH hangs, web pages load
partially), try:

```bash
sudo auroranet up ... --mtu 1280
```

## Windows

### `auroranet` is not recognized

The MSI adds `C:\Program Files\AuroraNet` to the machine `PATH`, but a terminal
opened before the installation keeps its old environment. Reopen PowerShell.
If the command is still missing, check the entry and use the full path as a
fallback (see [Windows client](03-windows.md)):

```powershell
$env:Path -split ';' | Select-String 'AuroraNet'
& "C:\Program Files\AuroraNet\auroranet.exe" status
```

### The service does not start

```powershell
Get-Service AuroraNet
Get-EventLog -LogName Application -Source AuroraNet -Newest 20
```

Check that `wintun.dll` is present in `C:\Program Files\AuroraNet`, that the
service runs as LocalSystem, and that no antivirus blocks the driver.

### The client stays `Connecting`

- Check the Windows clock (TLS skew).
- Test `curl.exe -I https://<DOMAIN>` in PowerShell.
- A corporate TLS-intercepting proxy may require importing the root certificate.
- Check that outbound port 443 is not filtered.

### Remove a corrupted configuration

```powershell
Stop-Service AuroraNet
Remove-Item -Recurse -Force "C:\ProgramData\AuroraNet"
Start-Service AuroraNet
```

Then enroll the machine again.

## Enrollment

### `setup key is invalid`

- The key may have expired or been revoked.
- Check that it was copied entirely, without spaces or line breaks.
- An `Ephemeral` key can only be used once.

### `context deadline exceeded`

The client cannot reach the management server:

```bash
curl -v https://vpn.example.com/api/health
```

Check DNS, port 443, the certificate, and any proxy.

### `x509: certificate signed by unknown authority`

A corporate TLS proxy is intercepting the connection. Import its root
certificate into the machine store, or use an unfiltered network.

### The peer appears twice

An old local configuration was reused. Delete the duplicate peer in the
dashboard, reset the local configuration, then enroll again.

## Peer connectivity

```bash
auroranet status -d
ping 100.x.y.z
auroranet networks
```

- `Relayed` is normal behind restrictive NAT; traffic works but with more
  latency.
- If ping fails, check access policies and groups.
- If only some networks/routes are missing, check the selection with
  `auroranet networks list`, then `auroranet networks select <NAME>` or
  `auroranet networks select all`.
- A local firewall may block the overlay interface: allow inbound traffic on the
  AuroraNet interface.

## Collect diagnostics

```bash
auroranet status -d
auroranet debug bundle
sudo journalctl -u auroranet --since "1 hour ago" > /tmp/auroranet.log
```

On Windows:

```powershell
auroranet status -d
auroranet debug bundle
```

Anonymize sensitive data before sharing:

```bash
auroranet status -d --anonymize
```

## Known limitations

- **MSI not Authenticode-signed**: SmartScreen appears on every installation.
- **No GUI**: no desktop application and no tray icon.
- **macOS, FreeBSD, Windows on ARM, Linux armv6/armv7** are not produced.
- **`--management-url` required** as long as `api.aurora-net.org` does not point
  to your server.
- **`.tar.gz` archives**: check that they are present in the release; otherwise
  use the `.deb`, the Arch package, or the next release.
- **Legacy `install.sh`**: `pkgs.netbird.io` apt repository and an unpublished
  UI; prefer the release artifacts.

If the problem persists, include the debug bundle, the version
(`auroranet version`), the OS, and the reproduction steps.
