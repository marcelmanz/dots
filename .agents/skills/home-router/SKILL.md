---
name: home-router
description: Set up or check the home Digi router (ZTE H3600P web UI at 192.168.1.1) for mlab - DHCP reservations, port forwards, IPv6 firewall, CGNAT and NAT loopback - by reading and changing it with router.py (password from rbw), and verify each change from mlab over ssh mlab-local. Use when the router was replaced or reset, when ssh mlab or *.marcel.cool stops working from outside, when a LAN device (TV box, projector) changes IP, or when the user asks what to configure on the router.
---

# Home router (Digi) for mlab

The router is a Digi ZTE H3600P (page title `H3600P V9.0`) at
`http://192.168.1.1`. The agent can read and change it with `router.py` next
to this file, which logs in with the password from rbw.

The password is in rbw, entry `F8748` (named after the previous router, same
password). Never print it, echo it, put it on a command line or in a file, or
ask the user for it: `router.py` reads it with `rbw get F8748` inside the
process and only sends a hash. If rbw is locked, ask the user to run
`! rbw unlock`.

Read freely. Before any change that `router.py post` makes, tell the user
exactly what will change and wait for a yes. Never change the WAN/PPPoE
connection, the admin password, Wi-Fi credentials or firmware, and never
reboot or factory-reset the router: a mistake there cuts the house off.

Never use unrelated SSH hosts from `~/.ssh/config` (such as `vps`) as an
outside vantage point without asking.

## Using router.py

It needs `requests` and `cryptography`:

```
py() { nix shell --impure --expr 'with import (builtins.getFlake "nixpkgs") {}; python3.withPackages (p: [p.requests p.cryptography])' -c python3 -I ~/.claude/skills/home-router/router.py "$@"; }
py login
py get "/?_type=menuView&_tag=ethWanStatus" "/?_type=menuData&_tag=wan_internet_lua.lua&TypeUplink=2&pageType=1"
py post "<menuData path>" key=value ...
```

Each call logs in, runs, and logs out. Failed logins lock the admin page for
a while, so after one failure stop and tell the user instead of retrying.

How the web UI works, as `router.py` reproduces it:

- Login: `login_entry` gives a session token, `login_token` a random string,
  and the POST to `login_entry` sends `sha256(password + random)`.
- Pages are `/?_type=menuView&_tag=<page>` (HTML) and their data
  `/?_type=menuData&_tag=<name>_lua.lua` (XML of `ParaName`/`ParaValue`).
- A `menuData` request answers `SessionTimeout` unless its `menuView` page was
  fetched first in the same session, so `get` the view, then the data, in one
  call.
- The view's HTML names its data endpoint in a `form-action` span. Fetch the
  view first and read that before guessing a tag.
- Changes are POSTs to the `menuData` path with `_sessionTOKEN` appended and a
  `Check` header (base64 RSA of `sha256(body)`, router public key in
  `router.py`). Copy the field names from the view's form, change one value,
  then `get` the data again to confirm.

The full menu is `menuTreeJSON` in the logged-in `/` page (ids are the
`menuView` tags). The session token there is written as `\x..` escapes.

| View (`menuView` tag) | Data (`menuData` tag) |
|---|---|
| `ethWanStatus` | `wan_internet_lua.lua&TypeUplink=2&pageType=1` (WAN `IPAddress`) |
| `localNetStatus` | `accessdev_landevs_lua.lua` (LAN devices) |
| `portForwardingMenu` | `firewall_portforwarding_m.lua` (`OBJ_FWPM_ID.*`) |
| `dmzMenu` | `firewall_dmz_m.lua` |
| `firewall` | `firewall_config_lua.lua` (`Level`), `firewall_dos_lua.lua` |

Not mapped yet: DHCP binding (likely under `lanMgrIpv4`) and the IPv6
firewall (likely under `lanMgrIpv6` or `firewall`).

## The network the config expects

Almost everything in `~/.config/nix` hard-codes this, so the router must match
it rather than the other way round.

| What | Value | Where in the config |
|---|---|---|
| LAN | `192.168.1.0/24`, gateway `192.168.1.1` | `hosts/mlab/default.nix` networkd |
| mlab | static `192.168.1.140`, no DHCPv4 | `hosts/mlab/default.nix` |
| mlab 10G NIC (in use, `enp1s0`) | `80:3f:5d:fd:d0:35` | `10-lan10g` |
| mlab 2.5G NIC (fallback) | `38:05:25:35:30:0a` | `20-lan2g5` |
| Xiaomi TV box | `70:68:71:f9:e9:e6` to `192.168.1.199` | `tvBoxHost`, `home-assistant.nix` |
| XGIMI H3 projector (Wi-Fi MAC) | `60:23:a4:a3:6a:5c` to `192.168.1.206` | `xgimiHost`, `home-assistant.nix` |

The projector's Bluetooth MAC ends in `...5d`. It is for the BLE wake only,
never for DHCP.

Public DNS is handled by `ddclient` on mlab (`hosts/mlab/ddclient.nix`): it
publishes the public IPv4 and the stable IPv6 to `ssh.marcel.cool` and
`marcel.cool` every 5 minutes. Nothing on the router is needed for DNS.

## Checklist after a new or reset router

1. LAN is `192.168.1.0/24` with the router on `.1`. Check from the laptop with
   `ip route` (default via `192.168.1.1`).
2. DHCP reservation for mlab's 10G MAC to `.140`, or a DHCP pool that excludes
   `.140`.
3. DHCP reservations for the TV box and the projector (table above).
4. WAN IPv4 on the router status page is public, not CGNAT (see below).
5. Port forwards to `192.168.1.140` (table below).
6. IPv6 firewall lets inbound traffic reach mlab's stable address.
7. Optional: DHCP DNS server or a static DNS entry `marcel.cool` to
   `192.168.1.140` (open item in `TODO.md`).

## Where things are in the ZTE web UI

For when the user clicks through it themselves. Menu names vary by firmware and
language, so give the likely names and ask for a screenshot when they don't
match.

- DHCP reservations: Local Network, LAN, DHCP Server, section "DHCP Binding"
  ("Asignación estática", "IP fija"). The reserved IP may have to sit inside
  the DHCP range. The old F8748 allowed at most 10 reservations.
- Port forwarding: Internet, Security, "Port Forwarding" ("Reenvío de
  puertos").
- IPv6 firewall: under Security ("Cortafuegos IPv6").
- WAN IP: Status, Internet or WAN.

Port forward form fields:

| Field | Value |
|---|---|
| WAN Host IP (start/end) | empty, meaning any source; else `0.0.0.0` |
| WAN Connection | the internet one, not VoIP or IPTV |
| WAN Port (start/end) | the external port or range |
| LAN Host IP | `192.168.1.140` |
| LAN Port (start/end) | same as the WAN port |

## Port forwards mlab expects

Derived from the firewall rules in `hosts/mlab/`. Re-check them there before
handing the list over, since services change.

| Port | Proto | What |
|---|---|---|
| 22 | TCP | SSH (`ssh.marcel.cool`) |
| 80, 443 | TCP | nginx, all `*.marcel.cool` |
| 3478 | TCP+UDP | coturn |
| 7881 | TCP | LiveKit |
| 50000-60000 | UDP | LiveKit media |
| 60000-61000 | UDP | mosh |
| 50300 | TCP | slskd |
| 8776 | TCP | Radicle node |

UDP 8189 (webcam WebRTC) and 8091 (local radio page) are LAN-only: don't
forward them.

If the router refuses to forward 80/443 or 22, its own remote management is
probably bound to that port on the WAN side: turn that off.

## Verifying from mlab

Use `ssh mlab-local` (root at `192.168.1.140`) for everything at home. `ssh
mlab` goes to `ssh.marcel.cool` over IPv4 only (`addressFamily = "inet"`), so
it depends on the router and is the thing being tested, not a tool.

mlab's address, route and DNS:

```
ssh mlab-local 'ip -br a show enp1s0; ip -4 route; resolvectl query cache.nixos.org'
```

Public IPs and what DNS publishes:

```
ssh mlab-local 'curl -4 -s https://api.ipify.org; echo; ip -6 -o addr show dev enp1s0 scope global mngtmpaddr'
dig +short A ssh.marcel.cool @1.1.1.1; dig +short AAAA ssh.marcel.cool @1.1.1.1
```

Find LAN devices by MAC (ping sweep, then the neighbour table):

```
ssh mlab-local 'for i in $(seq 2 254); do ping -c1 -W1 192.168.1.$i >/dev/null 2>&1 & done; wait; ip neigh show dev enp1s0 | grep -v -E "FAILED|INCOMPLETE"'
```

No MAC in the table means the device is not on the network at all, not that
the reservation failed.

See whether a connection to the public IP reaches mlab (tcpdump is not
installed; the `-c` command and its arguments must be separate words):

```
ssh mlab-local 'timeout 15 nix shell nixpkgs#tcpdump -c tcpdump -ni enp1s0 -c 5 tcp port 22 and not host <laptop-lan-ip>'
```

Run that in the background, then `ssh -4 mlab true` from the laptop.

## Reading the results

- A test from inside the house against the public IPv4 only proves NAT
  loopback (hairpin). If nothing reaches mlab, it is either a missing forward
  or a router without loopback, and the two can only be told apart from
  outside: the phone on mobile data with `nc -zv <public-ip> 22`, or an online
  port checker opened on the phone.
- The work laptop is not an outside vantage point when its IPv6 shares mlab's
  prefix: it is on the same LAN.
- IPv6 from the laptop to mlab works on the LAN without the router's firewall
  being involved, so it does not prove inbound IPv6 works from outside.
- CGNAT: if the router's WAN IPv4 is in `100.64.0.0/10` or `10.0.0.0/8`, no
  forward can work. The user has to ask Digi for a public IP ("IP pública",
  "salir del CG-NAT"). mlab's egress IP looks public either way, so only the
  router's WAN data settles it: `IPAddress` from `wan_internet_lua.lua` via
  `router.py`. A `10.x` second hop in `tracepath` is normal for Digi and
  proves nothing. On 2026-12-16 the line was behind CGNAT until
  the user added Digi's "Conexión Plus" (1 EUR/month, public dynamic IPv4).
  If a `100.x` WAN IP comes back, check that it is still active.
- If the forward works from outside but not from home, the router lacks NAT
  loopback. The fix is to make `ssh.marcel.cool` resolve to `192.168.1.140` on
  the LAN, in the Nix config, not on the router.

## Related config to check

- `hosts/mlab/uplink-failover.nix` moves the default route to a USB phone
  tether when the cable has no uplink. It is idle without a tether, but while
  it is active inbound connections fail (carrier NAT).
- Outage workarounds once lived in `nixos/configuration.nix` (build machine
  and `cache.marcel.cool` commented out), `hosts/work/default.nix`
  (`mlabTailnetHosts` block, cache substituter) and `hosts/mlab/default.nix`
  (`./tailscale.nix` import). Grep for "fiber" and "TEMPORARY" and make sure
  they are gone once the router works.
- Don't redeploy the laptop's build machine config before `ssh mlab` works
  from home: every build waits out the SSH timeout.
