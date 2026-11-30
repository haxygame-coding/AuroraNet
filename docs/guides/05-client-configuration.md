# Client configuration

The client reads its configuration from a JSON file, environment variables, and
command-line options. The daemon applies the configuration; the CLI sends
requests to it over a local socket.

## Files and paths

| Item | Linux | Windows |
| --- | --- | --- |
| Configuration | `/etc/auroranet/config.json` | `C:\ProgramData\AuroraNet\config.json` |
| Logs | `/var/log/auroranet/client.log` | `C:\ProgramData\AuroraNet\client.log` |
| Daemon socket | `/var/run/auroranet.sock` | named pipe `auroranet` |
| Service | `auroranet` (systemd) | `AuroraNet` |

The `--config` option points to another file. On Windows, the MSI explicitly
passes `C:\ProgramData\AuroraNet\config.json` to the service.

Do not edit the file while the service is running: stop the service, back up,
edit, then restart. Prefer the `auroranet up` / `auroranet down` commands, which
keep the state consistent.

## Main options

Global options can be used before or after the subcommand:

| Option | Purpose |
| --- | --- |
| `-m`, `--management-url` | Management server URL |
| `-k`, `--setup-key` | Enrollment setup key |
| `--setup-key-file` | Path to a file containing the key (mutually exclusive with `-k`) |
| `-n`, `--hostname` | Peer name in the dashboard |
| `-c`, `--config` | Configuration file path |
| `--daemon-addr` | Local daemon address |
| `-l`, `--log-level` | `trace`, `debug`, `info`, `warn`, `error` |
| `--log-file` | Log file(s), `console`, or `syslog` |
| `-s`, `--service` | Service name (default `auroranet`, `AuroraNet` on Windows) |
| `--anonymize` | Anonymize IPs/MACs/domains in logs and `status` |
| `--anonymize-level` | `default` or `strict` |

Options specific to `up`:

| Option | Purpose |
| --- | --- |
| `-F`, `--foreground-mode` | Run the daemon in the foreground |
| `--interface-name` | WireGuard interface name |
| `--wireguard-port` | Local WireGuard listening port |
| `--mtu` | Interface MTU |
| `--disable-auto-connect` | Do not reconnect when the service starts |
| `--network-monitor` | Network monitoring (enabled by default on Windows) |
| `--extra-dns-labels` | Additional DNS labels (32 max) |
| `--external-ip-map` | Public/private IP mapping |
| `--dns-resolver-address` | Local DNS resolver address |
| `--enable-local-metrics` | Local Prometheus endpoint |
| `--no-browser` | Do not open the browser for SSO |
| `--qr` | Print a QR code for SSO |

Example:

```bash
sudo auroranet up \
  --management-url https://vpn.example.com \
  --setup-key-file /root/aurora.key \
  --hostname gateway \
  --wireguard-port 51821 \
  --mtu 1280 \
  --disable-auto-connect
```

## Environment variables

Every option can be supplied through a variable prefixed with `NB_` (or `WT_`
for historical compatibility), in uppercase with underscores:

| Option | Variable |
| --- | --- |
| `--management-url` | `NB_MANAGEMENT_URL` |
| `--setup-key` | `NB_SETUP_KEY` |
| `--hostname` | `NB_HOSTNAME` |
| `--config` | `NB_CONFIG` |
| `--log-level` | `NB_LOG_LEVEL` |
| `--wireguard-port` | `NB_WIREGUARD_PORT` |
| `--mtu` | `NB_MTU` |
| `--disable-auto-connect` | `NB_DISABLE_AUTO_CONNECT` |
| `--interface-name` | `NB_INTERFACE_NAME` |
| `--extra-dns-labels` | `NB_EXTRA_DNS_LABELS` |

Example:

```bash
export NB_MANAGEMENT_URL=https://vpn.example.com
export NB_SETUP_KEY='<KEY>'
sudo -E auroranet up
```

Avoid setting both the variable and the option: the precedence depends on the
order of application and is confusing.

For the systemd service, variables can be persisted in `/etc/default/auroranet`
(referenced by the unit) or set with:

```bash
sudo auroranet service install --service-env NB_LOG_LEVEL=debug
```

## Profiles

Profiles keep several configurations (for example a production network and a
test network):

```bash
auroranet profile list
auroranet profile add lab
auroranet profile select lab
auroranet profile remove lab
```

The active profile is used by `up`, `status`, and the other commands. The
options are detailed in `auroranet profile --help`.

## DNS and peer resolution

- The internal domain is defined on the server (`AURORANET_MGMT_DNS_DOMAIN`,
  default `auroranet.selfhosted`).
- Names take the form `<hostname>.<domain>`.
- `--extra-dns-labels` adds labels for multi-network setups.
- If a local resolver conflicts, test with `nslookup` and check that the client
  installed its DNS rules.
- To disable client-side DNS management, use the profile settings or the
  corresponding `auroranet up` option (see `auroranet up --help`).

## Networks and routes

```bash
auroranet networks                 # same as `networks list`
auroranet networks list
auroranet networks select <NAME>    # replaces the current selection
auroranet networks select -a <NAME> # adds to the selection
auroranet networks select all      # accepts all networks, including future ones
auroranet networks deselect <NAME>
auroranet networks deselect all    # accepts no network
```

These commands choose the networks (and their routes) advertised by the server:
corporate networks, subnets, resources. `select all` also accepts networks
created later; `deselect all` removes access to every optional network. The
legacy `auroranet routes` alias still exists.

## SSH, exposure, and posture

- `auroranet ssh` opens an SSH session to a peer over the tunnel.
- `auroranet expose` publishes a local service through the AuroraNet proxy (if
  the server was installed with `AURORANET_ENABLE_PROXY=true`).
- `auroranet posture` sends the posture information requested by the server.

These features depend on the server configuration and policies.

## Logging and diagnostics

```bash
auroranet status -d
auroranet debug bundle          # diagnostic archive
auroranet debug log --help
auroranet debug log level debug
```

The debug bundle contains the configuration, logs, and network state. It may
contain IP addresses and peer names: use `--anonymize` before sharing it.

## Backing up the configuration

- **Linux**: back up `/etc/auroranet/config.json` (and the active profile in
  `/etc/auroranet/`).
- **Windows**: back up `C:\ProgramData\AuroraNet\config.json`.

The configuration contains the WireGuard private key and possibly other secrets:
treat it as sensitive (`chmod 600` on Linux, restrictive ACLs on Windows).

## Resetting a client

```bash
sudo auroranet down
sudo auroranet service stop
sudo rm -rf /etc/auroranet
sudo auroranet service start
```

On Windows:

```powershell
auroranet down
Stop-Service AuroraNet
Remove-Item -Recurse -Force "C:\ProgramData\AuroraNet"
Start-Service AuroraNet
```

You then need to enroll the machine again with a new setup key.
