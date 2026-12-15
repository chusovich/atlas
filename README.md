# atlas

NixOS configuration for **atlas**, a Raspberry Pi router for the `192.168.10.0/24` home LAN. It connects the LAN to the ISP, serves DHCP and DNS with ad blocking, and routes the LAN into a Tailscale tailnet.

## Network

| Role | Interface | Address | Notes |
| --- | --- | --- | --- |
| WAN | `enp1s0u1c2` (USB Ethernet) | DHCP from ISP | Named by MAC address in `configuration.nix` |
| LAN | `end0` (built-in NIC) | `192.168.10.1/24` | DHCP pool `.100`–`.200` |
| Tailnet | `tailscale0` | Assigned by Tailscale | Trusted by the firewall. Advertises `192.168.10.0/24` |

Traffic flow:

- **LAN → internet:** forwarded and NATed out the WAN.
- **Tailnet → LAN:** allowed through the subnet route.
- **LAN → tailnet:** blocked (see [Notes](#notes)).
- **Internet → router:** blocked, except DHCP replies from the ISP.

## Services

| Service | Defined in | Purpose | Reachable from |
| --- | --- | --- | --- |
| AdGuard Home | `adguard.nix` | DNS on `192.168.10.1:53`, DHCP on `end0`, ad blocking, web UI on port 3000 | LAN for DNS, DHCP, and UI. Tailnet for DNS and UI. |
| Tailscale | `tailscale-subnet-router.nix`, nix-core `tailscale` | Mesh VPN with Tailscale SSH enabled. Subnet router for the LAN | Tailnet. UDP 41641 on every interface |
| OpenSSH | nix-core `common` | Shell access | LAN port 22 and tailnet. Not WAN |
| Node exporter | nix-core `prometheus-exporters` | Prometheus metrics on port 9100 (systemd and textfile collectors) | LAN port 9100 and tailnet |
| Beszel agent | nix-core `beszel-agent-native` | System monitoring. Connects out to the hub at `http://jason:8090` | Outbound only (see [Notes](#notes)) |

## Key settings

### Routing and firewall (`configuration.nix`)

- **Networking:** systemd-networkd configures all interfaces. The WAN takes IPv4 by DHCP, and the LAN uses a static address. IPv6 is not configured.
- **Forwarding and NAT:** IP forwarding is enabled. `networking.nat` masquerades LAN traffic out the WAN.
- **Firewall:** nftables with default-deny inbound. `filterForward` drops forwarded traffic unless a rule allows it. Open ports:

  | Interface | Open ports |
  | --- | --- |
  | `end0` (LAN) | TCP 22, 53, 3000, 9100; UDP 53, 67 |
  | `enp1s0u1c2` (WAN) | UDP from source port 67 to port 68 (DHCP replies) |
  | `tailscale0` | Everything (trusted) |
  | All interfaces | UDP 41641 (Tailscale direct connections) |

- **Fallback DNS:** the router itself uses 1.1.1.1 and 9.9.9.9. MagicDNS takes over while Tailscale is up.

### AdGuard Home (`adguard.nix`)

- **Declarative only:** `mutableSettings = false`. Make changes in the file and deploy them. Changes made in the web UI don't persist.
- **Upstreams:** Cloudflare and Quad9 over DNS-over-HTTPS. The bootstrap resolvers 1.1.1.1 and 9.9.9.9 look up those hostnames.
- **DHCP:** IPv4 only, pool `192.168.10.100`–`.200`, 24-hour leases, domain `lan`. Put static hosts outside the pool.
- **Login:** user `admin`. The bcrypt hash is in the file. To change it, run `htpasswd -nBC 10 admin`, paste the hash (the part after `admin:`) into `adguard.nix`, and deploy.

### Tailscale (`tailscale-subnet-router.nix` and nix-core `tailscale`)

- **Subnet route:** advertises `192.168.10.0/24`. Approve the route in the Tailscale admin console, or auto-approve it with `autoApprovers` in the tailnet policy. Clients can't use it until it's approved.
- **Login flags:** nix-core passes `--ssh`, `--advertise-tags=tag:server`, and `--reset` to `tailscale up`. These run only when the node logs in. The auth key must be allowed to apply `tag:server`.
- **Deploys:** `tailscaled` is not restarted during activation, so deploys over Tailscale SSH don't drop. An updated `tailscaled` takes effect on the next reboot.

### Base system (nix-core `common`)

- Flakes enabled. Installed tools: `git`, `gh`, `helix`, `just`.
- Weekly garbage collection that deletes generations older than 30 days.
- Timezone `America/New_York` (default).
- Admin user `admin` in the `wheel` group.
- `root` and `admin` are trusted Nix users, so deploys can copy unsigned local builds.
- Boots with extlinux, not GRUB or systemd-boot.

### Hardware watchdog (`configuration.nix`)

- **Runtime:** systemd feeds the bcm2835 hardware watchdog (`/dev/watchdog`) with a 30-second timeout (`RuntimeWatchdogSec`). If the router hangs, the hardware resets it.
- **Reboot and shutdown:** `RebootWatchdogSec` is 3 minutes. If a reboot or shutdown stalls, the hardware resets the router after that timeout.
- **Verify:** `ls -l /dev/watchdog`, `wdctl`, and `systemctl show -p RuntimeWatchdogUSec -p RebootWatchdogUSec`. If `/dev/watchdog` is missing, check that `bcm2835_wdt` loads. Add it with `boot.kernelModules` if needed.

### Pinned inputs (`flake.nix`)

- `nixpkgs`: `nixos-unstable-small`.
- `nix-core`: `v2026.12.0`, built against this flake's nixpkgs.

## Secrets

Secrets are not stored in this repo. Create these root-only files on atlas before the first activation. The [nix-core README](https://github.com/chusovich/nix-core#secrets-host-local-files) has the commands.

| Path | Contents |
| --- | --- |
| `/var/lib/secrets/tailscale_auth_key` | Tailscale auth key, one line, no prefix. Used on first login |
| `/var/lib/secrets/beszel_token` | One line: `TOKEN=<beszel token>` |

## Repository layout

| File | Purpose |
| --- | --- |
| `flake.nix` | Inputs, the `atlas` host, and the nix-core modules it imports |
| `configuration.nix` | Base system: boot, networking, firewall, NAT, and Tailscale and exporter settings |
| `adguard.nix` | AdGuard Home DNS, DHCP, ad blocking, and web UI |
| `tailscale-subnet-router.nix` | Subnet route for the LAN and the forward rule that allows it |
| `hardware-configuration.nix` | Generated by `nixos-generate-config`. Don't edit by hand |
| `justfile` | Deploy commands |
| `opencode.json` | OpenCode config. Adds the `mcp-nixos` server for NixOS package and option lookups |

## Notes

- **LAN devices can't start connections to the tailnet.** The forward rule allows only tailnet → LAN. Replies to connections that tailnet clients started still work.
- **The Beszel firewall rule matches nothing.** `flake.nix` scopes nix-core's Beszel rule (45876) to `br0`, which atlas doesn't have, so the rule is inactive. Leave it until nix-core can drop the rule ([chusovich/nix-core#19](https://github.com/chusovich/nix-core/issues/19)). Don't remove the `br0` line first, because an empty list opens 45876 on every interface.
- **Beszel doesn't need an inbound port.** The agent connects out to the hub, `jason`, over the tailnet, so the 45876 rule is unnecessary.
- **The `admin` account may still have its default password.** nix-core's `common` module creates `admin` with `initialPassword = "password"`, and OpenSSH allows password logins by default. If the password hasn't been changed on the host, run `passwd admin` on atlas. Then add SSH keys for `admin` and set `services.openssh.settings.PasswordAuthentication = false;`.
- **The generation limit from nix-core doesn't apply.** nix-core sets a 10-generation limit for systemd-boot. atlas uses extlinux, which keeps 20 generations by default.
- **Build flags.** `switch` and `test` disable build sandboxing and syscall filtering. The repo doesn't say why. See the comments in `justfile`.
