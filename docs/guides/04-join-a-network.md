# Join a network

A peer joins an AuroraNet network with two pieces of information:

1. the management server URL;
2. a **setup key** created by a network administrator.

## Before you start

- The client is installed ([Linux](02-linux.md) or [Windows](03-windows.md)).
- The server is reachable over HTTPS on its domain.
- You have an administrator account on the dashboard, or an administrator has
  given you a setup key.

## Create a setup key (administrator)

1. Open the dashboard: `https://vpn.example.com`.
2. Menu **Setup Keys** → **Create Setup Key**.
3. Fill in:
   - **Name**: an explicit name (`alice-laptop`, `ci-server`, ...);
   - **Type**: `Reusable` for several machines, `Ephemeral` for a single one;
   - **Expiration**: validity period;
   - **Auto-groups**: group(s) the peers will be attached to.
4. Create it, then copy the key immediately: it is shown only once.

A setup key is a secret. Do not put it in a public Git repository, a ticket, or
a team chat. For a fleet, prefer several named keys so you can revoke one
without touching the others.

## Enroll the machine

### Linux

```bash
sudo auroranet up \
  --management-url https://vpn.example.com \
  --setup-key <KEY>
```

### Windows (administrator PowerShell)

```powershell
auroranet up `
  --management-url https://vpn.example.com `
  --setup-key <KEY>
```

If the binary is not on PATH:

```powershell
& "C:\Program Files\AuroraNet\auroranet.exe" up `
  --management-url https://vpn.example.com `
  --setup-key <KEY>
```

### Without a setup key (SSO)

If the server is configured with an identity provider:

```bash
sudo auroranet up --management-url https://vpn.example.com
```

The client opens the browser. On a machine without a display:

```bash
sudo auroranet up -m https://vpn.example.com --no-browser
# or
sudo auroranet up -m https://vpn.example.com --qr
```

## What happens

1. The client contacts the management server over HTTPS.
2. It authenticates with the setup key.
3. The server creates a peer, assigns it an overlay address `100.x.y.z`, and
   adds it to the configured groups.
4. The client retrieves the WireGuard configuration, the signal server, and the
   relays.
5. Connections to other peers are established peer-to-peer when possible, or
   through the relay otherwise.

## Verify enrollment

On the machine:

```bash
auroranet status
auroranet status -d
```

Expected:

```text
Management: Connected
Signal: Connected
```

And a `100.x.y.z` address.

In the dashboard:

- **Peers** should list the machine under the hostname it used;
- the peer should be `Connected`;
- the groups should match those of the setup key.

Connectivity test to another peer:

```bash
ping 100.x.y.z
```

## Peer names (MagicDNS)

By default, the internal DNS domain is `auroranet.selfhosted`. A peer named
`web-server` is then reachable at:

```text
web-server.auroranet.selfhosted
```

The domain is configurable on the server with `AURORANET_MGMT_DNS_DOMAIN`.
Check the value in the dashboard or in `config.yaml`, then test:

```bash
nslookup web-server.auroranet.selfhosted
```

If resolution does not work, the client DNS may be disabled or another resolver
may take precedence. See [Client configuration](05-client-configuration.md).

## Access and policies

A connected peer does not necessarily see every other peer: access depends on
the dashboard policies.

- By default, a new account may have an all-to-all policy.
- To segment, create groups and policies in **Access Control**.
- The setup key determines the peer's initial group; without a group, it may see
  nothing.
- After a policy change, the configuration propagates within seconds to minutes.

## Multiple machines

- Use a **Reusable** key for a fleet, or one key per machine.
- Give an explicit `--hostname` so machines are easy to find in the dashboard.
- Client profiles keep several configurations on the same machine
  (`auroranet profile --help`).

## Revoke or remove a peer

- **Remove a peer**: dashboard → **Peers** → select → **Delete**. The client
  loses access to the network.
- **Revoke a key**: dashboard → **Setup Keys** → delete the key. Peers already
  enrolled are not deleted, but the key can no longer be used.
- **Disconnect locally**: `auroranet down`. This tears down the tunnel but does
  not delete the peer on the server.

After removal, delete the local configuration if the machine changes purpose:

```bash
sudo auroranet down
sudo auroranet service stop
# Linux: back up before deleting
sudo rm -rf /etc/auroranet
```

On Windows, delete `C:\ProgramData\AuroraNet` after uninstalling.

## Common errors

| Message / symptom | Likely cause | Fix |
| --- | --- | --- |
| `failed to connect to daemon` | service stopped | start the service |
| `context deadline exceeded` reaching management | DNS, port 443, TLS | test `curl -I https://<DOMAIN>` |
| `setup key is invalid` | revoked, mistyped, or expired key | create a new key |
| `peer is already registered` | existing local configuration | `auroranet down`, clean the profile |
| `x509: certificate signed by unknown authority` | corporate TLS proxy | add the root certificate |
| peer connected but no access | policies / groups | check **Access Control** |

See also [Troubleshooting](06-troubleshooting.md).
