# huginn: muninn's secondary

`huginn` (`modules/hosts/huginn/huginn.nix`) is a physical x86_64 machine running NixOS, the secondary to
`muninn`. It runs a second copy of each service the rest of the fleet depends on, and every client tries muninn
first and falls back to huginn on its own when muninn stops answering. Nothing moves between them (no floating
address, no replication): each client simply knows both servers.

It was `mjolnir` until December 2026: the same machine, disk and SSH host key, renamed in place.

| What     | huginn                                                                                             |
| -------- | -------------------------------------------------------------------------------------------------- |
| Boot     | UEFI, systemd-boot (from `base`)                                                                   |
| Disk     | disko (`_disk-config.nix`): GPT, 1 GiB ESP at `/boot`, ext4 root. No LUKS, so it boots unattended  |
| Users    | `alberth` (primary)                                                                                |
| Network  | `enp0s31f6` at `10.0.6.156` (UniFi DHCP reservation); Tailscale; SSH (keys only)                   |
| TLS      | certbot (LuaDNS) for `huginn.home.matos.cc` and `huginn.ts.matos.cc`                               |

## Failover

The servers and their order are in `modules/den/_home-servers.nix`, which the aspects below read. Moving an entry
there changes which one is the primary everywhere.

| Service        | How clients fall back to huginn                                                                                                              |
| -------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| NTP            | `local.ntp.serverHosts` lists muninn, then huginn, then the public pool ([NTP](ntp.md))                                                      |
| SMTP relay     | Postfix's `relayhost` is muninn and `smtp_fallback_relay` huginn ([Mail](mail.md))                                                           |
| Attic cache    | a second, independent `magnanix` cache: substituter priority 42 after muninn's 41, pushed to by every host ([Binary cache](binary-cache.md)) |
| Remote builder | after fortuna and muninn in magnus's builders ([Remote builders](remote-builders.md))                                                        |
| CI cache       | the `attic-cache` action tries huginn when muninn doesn't answer ([CI](ci.md))                                                               |

Names, all outside this flake:

- **UniFi** (local DNS, 10.0.4.1): the client record `huginn.home.matos.cc`, and the CNAME
  `smtp2.home.matos.cc` → `huginn.home.matos.cc` (muninn's is `smtp.home.matos.cc`).
- **LuaDNS** (`dns-matos-cc`): `huginn.ts.matos.cc`, generated from the Tailscale API by its "Tailscale sync"
  workflow. `ts.matos.cc` holds only those generated records, so Tailscale clients reach the relays by the
  servers' own `.ts` names rather than `smtp*.ts` CNAMEs.

`update-all-magnanix` switches muninn and then huginn, one at a time, before the other hosts, so one of the two is
always up while the other restarts.

### Checking names from the LAN

The UniFi gateway intercepts every DNS query on port 53, including `dig @1.1.1.1` or a query sent straight to
LuaDNS's servers, and answers it through its own encrypted-DNS upstreams (Cloudflare, Google and Quad9). So a
query from the LAN shows what the gateway answers, not what's published. To see the published records, use DNS
over HTTPS:

```sh
curl -s -H 'accept: application/dns-json' \
  'https://cloudflare-dns.com/dns-query?name=huginn.ts.matos.cc&type=A' | jq .Answer
```

A name looked up before it existed is cached as missing, upstream of the gateway, for up to half an hour (huginn.ts took
about that long). Flushing the gateway's dnsmasq (`killall -HUP dnsmasq`) or toggling its encrypted DNS doesn't clear
that; wait it out. An NXDOMAIN carrying an older SOA serial than a fresh lookup's is such a cached answer.

## Secrets

In `amatos/secrets`; edit with `sops <file>` (see [Secrets](secrets.md#editing)):

| File : secret                                   | Value                                                                       |
| ----------------------------------------------- | --------------------------------------------------------------------------- |
| `hosts/huginn.yaml` : `atticd_env`              | `ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64=...`, huginn's own atticd token key |
| `hosts/huginn.yaml` : `fastmail_smtp_password`  | a Fastmail app password of its own, so it can be revoked separately         |
| `hosts/huginn.yaml` : `attic_push_token`        | huginn's push token for muninn's cache                                      |
| `hosts/<host>.yaml` : `attic_push_token_huginn` | each pushing host's token for huginn's cache                                |

huginn also decrypts `common/alberth_password.yaml`, `common/certbot_luadns.yaml` and
`common/github_secrets_repo_access_token.yaml`, all with its SSH host key, `host_huginn` in `.sops.yaml`.

## Bringing up huginn's cache

huginn's cache is created by hand, like muninn's ([Binary cache](binary-cache.md)). After the first switch, on
huginn:

```sh
atticd-atticadm make-token --sub alberth --validity "1y" \
  --pull '*' --push '*' --delete '*' --create-cache '*' --configure-cache '*' \
  --configure-cache-retention '*' --destroy-cache '*'   # admin token; keep it in 1Password
attic login huginn http://huginn.home.matos.cc:8080/ <admin-token>
attic cache create magnanix --public
attic cache configure magnanix --priority 42            # match the clients' ?priority=42
attic cache info magnanix                               # the public key
```

Then:

1. Put the public key in huginn's `atticPublicKey` in `modules/den/_home-servers.nix`. Until then clients leave
   huginn's cache out.
2. For each pushing host (magnus, fortuna, muninn, huginn), mint a token on huginn with
   `atticd-atticadm make-token --sub <host> --validity "1y" --pull magnanix --push magnanix` and store it with
   `sops hosts/<host>.yaml` as `attic_push_token_huginn`. Mint huginn's token for muninn's cache on muninn and
   store it as `attic_push_token` in `hosts/huginn.yaml`.
3. For CI, mint one more on huginn and add it to the repository's Actions secrets as `ATTIC_TOKEN_HUGINN`.
4. Push `amatos/secrets`, `nix flake update secrets`, commit, and deploy the fleet.

## Reinstalling

A reinstall must keep huginn's SSH host key, since it's `host_huginn`, the key its secrets are encrypted to. Keep
a copy of `/etc/ssh/ssh_host_ed25519_key{,.pub}` in 1Password. To reinstall, with
the machine booted into any Linux you can SSH into as root, such as the NixOS installer (see
[minixos](minixos.md#target-requirements)), from the dev shell:

```sh
staging="$(mktemp -d)"
install -d -m 755 "$staging/etc/ssh"
# copy the host key pair from 1Password into $staging/etc/ssh/ssh_host_ed25519_key{,.pub}
nixos-anywhere --flake .#huginn --extra-files "$staging" root@<address>
```

The drive's `/dev/disk/by-id/...` path is in `modules/hosts/huginn/_disk-config.nix`; disko wipes it.

After that, `deploy-magnanix` on huginn or `update-all-magnanix` from magnus keeps it up to date.
