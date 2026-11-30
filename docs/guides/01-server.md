# Self-hosted server

This guide installs the complete AuroraNet server (management, signal, relay,
STUN/TURN, and dashboard) with Docker Compose and a built-in Traefik reverse
proxy that handles Let's Encrypt certificates.

## 1. Prerequisites

- A Linux **amd64** host: Ubuntu 22.04/24.04 or Debian 12/13 recommended.
- Docker Engine and the Docker Compose plugin (`docker compose version`).
- `curl` and `jq`.
- A public name (FQDN) pointing to the host, for example `vpn.example.com`.
- Ports **80/tcp**, **443/tcp**, and **3478/udp** reachable from the Internet.
- `sudo` access (the script drives Docker and writes configuration files).

The server must be able to reach the Internet to pull GHCR images and obtain a
Let's Encrypt certificate.

## 2. DNS

Create the record before starting the installation: Let's Encrypt validates the
domain over HTTP-01 on port 80.

| Name | Type | Value |
| --- | --- | --- |
| `vpn.example.com` | `A` | Public IPv4 address of the server |
| `vpn.example.com` | `AAAA` | Public IPv6 address, only if the host has one |

Important points:

- On Cloudflare, set the record to **DNS only** (grey cloud). The Cloudflare
  proxy blocks HTTP-01 validation and breaks the gRPC stream.
- Do not include a scheme, port, or trailing dot in the name.
- Verify resolution before continuing:

```bash
dig +short vpn.example.com
```

The command must return the server's public IP address.

## 3. Ports and firewall

```bash
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw allow 3478/udp
# only if you enable the AuroraNet proxy:
sudo ufw allow 51820/udp
sudo ufw reload
```

| Port | Purpose |
| --- | --- |
| 80/tcp | HTTP to HTTPS redirect and ACME validation |
| 443/tcp | Dashboard, management API, signal, and relay (all through Traefik) |
| 3478/udp | STUN/TURN, required for NAT traversal |
| 51820/udp | Optional, peer-to-peer connections of the AuroraNet proxy |

If the host is behind NAT (private cloud, home router), also publish the public
IP in `AURORANET_TURN_EXTERNAL_IP`; otherwise remote peers will have connection
problems.

## 4. Installation

Work in a dedicated directory: the script writes its files into the current
directory and refuses to reset an existing installation.

```bash
mkdir -p ~/auroranet && cd ~/auroranet

curl -fsSL \
  https://raw.githubusercontent.com/haxygame-coding/auroranet/main/infrastructure_files/getting-started.sh \
  -o getting-started.sh
chmod +x getting-started.sh

sudo AURORANET_DOMAIN=vpn.example.com \
     AURORANET_EMAIL=admin@example.com \
     AURORANET_NON_INTERACTIVE=true \
     ./getting-started.sh
```

Useful variables:

| Variable | Purpose | Default |
| --- | --- | --- |
| `AURORANET_DOMAIN` | Public FQDN | prompted |
| `AURORANET_EMAIL` | Let's Encrypt e-mail address | prompted |
| `AURORANET_NON_INTERACTIVE` | `true` to ask no questions | `false` |
| `AURORANET_REVERSE_PROXY_TYPE` | `0` built-in Traefik, `1` external Traefik, `2` Nginx, `3` NPM, `4` Caddy, `5` exposed ports | `0` |
| `AURORANET_ENABLE_PROXY` | Enable the AuroraNet outbound proxy | `false` |
| `AURORANET_ENABLE_CROWDSEC` | Enable CrowdSec | `false` |
| `AURORANET_TURN_EXTERNAL_IP` | Public IP of a server behind NAT | empty |
| `AURORANET_MGMT_DNS_DOMAIN` | Domain used for peer names (MagicDNS) | `auroranet.selfhosted` |

Without `AURORANET_REVERSE_PROXY_TYPE=0`, the built-in Traefik is not used: your
own reverse proxy must terminate TLS and route the domain to the dashboard and
the server. In that case, open only the ports that are actually used.

## 5. Generated files

The script creates in particular:

```text
docker-compose.yml     # Traefik, dashboard, auroranet-server services (+ proxy/CrowdSec)
config.yaml            # server configuration (management, signal, relay, TURN)
dashboard.env          # dashboard variables (endpoints, OIDC)
.env                   # local secrets (e.g. CrowdSec key), mode 600
proxy.env              # proxy token, when enabled
traefik-dynamic.yaml   # proxy TCP routing, when enabled
crowdsec/              # CrowdSec configuration, when enabled
```

Persistent data lives in Docker volumes, notably `auroranet_data` (server state
and database) and `auroranet_traefik_letsencrypt` (certificates).

Do not edit `config.yaml` by hand without a backup: it is referenced by the
`auroranet-server` container.

## 6. Start and verify

The script normally starts the containers itself. Otherwise:

```bash
cd ~/auroranet
sudo docker compose up -d
sudo docker compose ps
```

Checks:

```bash
curl -I https://vpn.example.com
sudo docker compose logs -f auroranet-server
sudo docker compose logs -f auroranet-traefik
```

The dashboard is available at `https://vpn.example.com`. The first account
created during onboarding becomes the administrator.

If the certificate has not been issued yet, wait a minute and reload: Traefik
may still be completing the ACME challenge.

## 7. Create the first setup key

1. Sign in to the dashboard.
2. Complete onboarding (administrator account, network name).
3. Open **Setup Keys** in the menu.
4. Click **Create Setup Key**.
5. Choose a name, a validity period, and a type:
   - **Reusable**: several machines, useful for a fleet;
   - **Ephemeral**: the key is consumed after one enrollment, suited to
     disposable machines or CI.
6. Optionally attach a group: that group determines the access policies
   applied to the peer.
7. Copy the key: it will not be displayed in full again.

Client enrollment is described in [Join a network](04-join-a-network.md).

## 8. Day-to-day operations

### Update

Back up first (next section), then:

```bash
cd ~/auroranet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
```

The images are published on GHCR under `ghcr.io/haxygame-coding/auroranet-*`.
Avoid `latest` in production: pin version tags in `docker-compose.yml`.

### Read the logs

```bash
sudo docker compose logs --tail=200 auroranet-server
sudo docker compose logs --tail=200 auroranet-traefik
sudo docker compose logs --tail=200 auroranet-dashboard
```

### Back up

Stop the services to get a consistent database:

```bash
cd ~/auroranet
sudo docker compose stop

sudo tar -czf ~/auroranet-config-$(date +%F).tar.gz \
  docker-compose.yml config.yaml dashboard.env .env proxy.env traefik-dynamic.yaml

# Find the actual volume name (Compose may prefix it):
sudo docker volume ls | grep auroranet_data
sudo docker run --rm \
  -v "$(sudo docker volume ls -q | grep auroranet_data | head -1)":/data \
  -v "$PWD":/backup alpine \
  tar -czf /backup/auroranet-data-$(date +%F).tar.gz -C /data .

sudo docker compose start
```

Also keep the certificate volume if you want to avoid requesting a new
certificate: `auroranet_traefik_letsencrypt`.

### Restore

```bash
cd ~/auroranet
sudo docker compose down
sudo tar -xzf ~/auroranet-config-YYYY-MM-DD.tar.gz
sudo docker run --rm \
  -v "$(sudo docker volume ls -q | grep auroranet_data | head -1)":/data \
  -v "$PWD":/backup alpine \
  sh -c 'cd /data && tar -xzf /backup/auroranet-data-YYYY-MM-DD.tar.gz'
sudo docker compose up -d
```

### Uninstall

```bash
cd ~/auroranet
sudo docker compose down          # keeps the volumes
# or, to remove everything (irreversible):
# sudo docker compose down --volumes
```

The generated files remain in the directory. Delete them only after saving what
you need.

## 9. External reverse proxy

| Type | Value | Notes |
| --- | --- | --- |
| Built-in Traefik | `0` | Automatic TLS and routing, ports 80/443 |
| External Traefik | `1` | Provide the network, entrypoint, and certresolver |
| Nginx | `2` | The script generates `nginx-auroranet.conf` |
| Nginx Proxy Manager | `3` | The script generates `npm-advanced-config.txt` |
| Caddy | `4` | The script generates `caddyfile-auroranet.txt` |
| Manual | `5` | Ports are exposed; routing is up to you |

With an external proxy, the dashboard and the API must be reachable on the same
name and gRPC traffic must be forwarded over HTTP/2. Declare the proxy address in
`AURORANET_TRUSTED_PEERS` so client IPs are reported correctly.

## 10. Security

- Keep `config.yaml`, `.env`, and `proxy.env` at mode `600`.
- Never expose the database or the containers' internal ports.
- Update Docker and the images regularly.
- Restrict SSH access to the host and monitor the Traefik logs.
- Back up before every update and test a restore at least once.

If something goes wrong, see [Troubleshooting](06-troubleshooting.md).
