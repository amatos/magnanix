# UniFi Hurricane Electric tunnel

The UniFi router carries a Hurricane Electric 6in4 IPv6 tunnel (`he-ipv6`). A systemd timer on the router runs
`he-ipv6.sh` every 5 minutes: when the public IPv4 changes, or the interface is missing, it tells
tunnelbroker.net the new address, rebuilds the tunnel and its default IPv6 route, and makes sure the `ip6tables`
rules for the interface are in place.

The firewall rules live in their own chains, `HE_FORWARD` and `HE_INPUT` (and `HE_FORWARD` in the mangle table, for
the MSS clamp). Each run reloads them atomically with `ip6tables-restore --noflush` and keeps a single jump to
each as the first rule of `FORWARD`/`INPUT`, ahead of UniFi's own chains. UniFi doesn't treat `he-ipv6` as a WAN,
so these rules are the tunnel's whole firewall: from the tunnel only replies and ICMPv6 get in, to the router or
the LAN. When UniFi reprovisions its firewall the jumps are gone until the next run, at most 5 minutes later.

The LAN must use the tunnel's **Routed /64** from tunnelbroker.net (UniFi: the network's IPv6 set to Static,
`<routed prefix>::1/64`), not the "Client IPv6 Address" /64: that one is the tunnel's own link, and HE doesn't
send traffic for LAN clients' addresses in it back down the tunnel.

The router doesn't run Nix, so magnanix doesn't manage it as a host. The files live in
[`pkgs/unifi-he-tunnel/`](../pkgs/unifi-he-tunnel/), and the dev shell's `unifi-he-tunnel` command copies them over
SSH.

| File in magnanix                       | On the router                         | Mode |
| -------------------------------------- | ------------------------------------- | ---- |
| `pkgs/unifi-he-tunnel/he-ipv6.sh`      | `/data/scripts/he-ipv6.sh`            | 0700 |
| secret `hosts/unifi/he_tunnel_env`     | `/data/scripts/he-ipv6.env`           | 0600 |
| `pkgs/unifi-he-tunnel/he-ipv6.service` | `/etc/systemd/system/he-ipv6.service` | 0644 |
| `pkgs/unifi-he-tunnel/he-ipv6.timer`   | `/etc/systemd/system/he-ipv6.timer`   | 0644 |

The script also keeps its last-seen IPv4 in `/data/scripts/he-last-ip.txt`.

## Credentials

`HE_USER`, `HE_KEY` and `HE_TUNNEL_ID` are the nix-secrets secret `hosts/unifi/he_tunnel_env`, an environment file:

```sh
HE_USER="..."
HE_KEY="..."
HE_TUNNEL_ID="..."
```

Only the admin YubiKeys can decrypt it (the router has no age). `unifi-he-tunnel deploy` decrypts it on your machine
into a shell variable and sends it to the router over SSH, so it is never written to disk locally. On the router the
service reads it with `EnvironmentFile=`; the script refuses to run without the three variables, and passes the
credentials to `curl` on stdin so they don't show up in `ps`. Never put them back in `he-ipv6.sh`.

To change them: `secrets edit hosts/unifi/he_tunnel_env`, push `amatos/secrets`, `nix flake update secrets`, then
deploy again. See [Secrets](secrets.md).

## Deploying

From a magnanix checkout, with a YubiKey plugged in and SSH access to the router as root. `unifi` must resolve
from your machine. A deploy opens about seven SSH connections, so use a key, or share one connection with
`ControlMaster auto` / `ControlPersist` in `~/.ssh/config`:

```sh
nix develop --command unifi-he-tunnel deploy   # or just `unifi-he-tunnel` in the dev shell
nix develop --command unifi-he-tunnel status   # timer, last run, tunnel address
```

`deploy` decrypts the secret from the **locked** `secrets` input, copies the four files, reloads systemd, enables
and restarts the timer, and starts one run straight away. Run it again after changing any of the files or the
secret.

| Variable           | Default                                               |
| ------------------ | ----------------------------------------------------- |
| `UNIFI_HOST`       | `root@unifi`                                          |
| `HE_TUNNEL_SECRET` | `<secrets input>/hosts/unifi/he_tunnel_env.enc`       |
| `HE_TUNNEL_FILES`  | `pkgs/unifi-he-tunnel` in the flake                   |

To deploy a secret you haven't pushed yet, point at the clone:
`HE_TUNNEL_SECRET=~/Developer/secrets/hosts/unifi/he_tunnel_env.enc unifi-he-tunnel deploy`.

## Firmware updates

UniFi OS keeps `/data` across reboots and firmware updates, but a firmware update can reset `/etc`, removing the
two units. After an update, if `unifi-he-tunnel status` shows no timer, run `unifi-he-tunnel deploy` again.

## Tests

`pkgs/unifi-he-tunnel.bats` covers the deploy command with `ssh` and `age` stubbed, and
`pkgs/unifi-he-tunnel/he-ipv6.bats` the router script's firewall section with `ip6tables` stubbed. `test-scripts`
runs both and shellchecks both scripts. See [Testing scripts](testing-scripts.md).
