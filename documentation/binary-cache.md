# Binary cache

`muninn` and, as its fallback, `huginn` each run an [Attic](https://github.com/zhaofengli/attic) binary cache
server, from `den.aspects.attic.server` (`modules/packages/attic.nix`). The two caches are independent: each has
its own signing key, token key and storage, and every pushing host pushes to both, so huginn's only holds what was
pushed after it was set up (see [huginn](huginn.md#bringing-up-huginns-cache)). The servers and their order are in
`modules/den/_home-servers.nix`. The rest of this page describes muninn's; huginn's is the same with its own name.

Each server serves port 8080 (open in its firewall) under two names: `<host>.home.matos.cc` on the LAN and
`<host>.ts.matos.cc` over Tailscale. It rejects requests addressed to any
other name, such as an IP address. The URLs it hands out (for `attic push`, for example) use whichever of the two
names the client used, so a client off the LAN can use the Tailscale name throughout. The data and its
SQLite database live in `/var/lib/atticd`. Objects that were neither pushed nor downloaded in the last 3 months
are garbage-collected.

Switching `muninn` restarts atticd, so the cache can be unavailable for a minute or two (clients use huginn's
meanwhile). On SIGTERM atticd waits for
open transfers to finish, so its stop timeout is cut from systemd's 90 s to 10 s: a client mid-download would
otherwise keep the cache down for the full 90 s before atticd is killed anyway. Transfers cut off by the restart are
retried (`attic watch-store`) or built locally instead (CI's `--fallback`, see [CI](ci.md)).

The server signs its access tokens with the secret `hosts/<host>/atticd_env`, an environment file that
sets `ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64`. Replacing it invalidates every token issued with it. To rotate it,
generate a key with `openssl genrsa -traditional 4096 | openssl base64 -A`, paste it in with
`secrets edit hosts/<host>/atticd_env`, push and lock it (see [Secrets](secrets.md#editing)), and switch the
host, which restarts atticd.

Caches and tokens are created with commands, not from the flake. After the first switch on `muninn`, run this
there once:

```sh
# An admin token; keep it in 1Password
atticd-atticadm make-token --sub alberth --validity "1y" \
  --pull '*' --push '*' --delete '*' --create-cache '*' --configure-cache '*' \
  --configure-cache-retention '*' --destroy-cache '*'

attic login muninn http://muninn.home.matos.cc:8080/ <admin-token>
attic cache create magnanix --public   # anyone on the LAN can pull; pushing needs a token
attic cache info magnanix              # prints the public key that clients trust
```

A machine that only pushes gets a narrower token (see [Pushing to the cache](#pushing-to-the-cache)).

## Using the cache

Every host pulls from the caches through `den.aspects.attic.client` (in `attic.nix`), which `base` includes. It
adds each cache to `extra-substituters` and its public key to `extra-trusted-public-keys`. The substituter URLs set
the priority (`?priority=41` for muninn, `42` for huginn; cache.nixos.org is 40, and lower wins), so Nix still
takes what cache.nixos.org has from there, gets the rest (unfree packages, the flake's own builds) from muninn, and
only asks huginn for what muninn can't supply. A server whose `atticPublicKey` in `_home-servers.nix` is still
`null` is left out. On macOS these land in `determinateNix.customSettings`, on NixOS in `nix.settings`;
both end up in `/etc/nix/nix.custom.conf`.

- **Server names:** the `.home.matos.cc` names by default; the `tailscale` aspect switches them to the
  `.ts.matos.cc` names by setting `local.attic.via = "tailscale"`, the same way it switches the mail relays.
- **Unreachable cache:** the client also sets `connect-timeout = 5`, so a host that can't reach a server (off the
  LAN, with Tailscale down, or the server switching) loses a few seconds rather than curl's default 300 s before Nix skips the cache.
  The setting applies to every substituter.
- **Recreating a cache** changes its signing key. Update that server's `atticPublicKey` in
  `modules/den/_home-servers.nix` with the output of `attic cache info magnanix`, or substitution from it fails
  signature checks.

Pulling needs no token because the cache is public. Pushing by hand (`attic push magnanix <path>`) needs
`attic login` with a push token on that machine.

## Pushing to the cache

`den.aspects.attic.push` (in `attic.nix`) runs `attic watch-store` as root on magnus, muninn, huginn and fortuna,
one watcher per server. Each pushes every store path that becomes valid on the host, with its closure, to that
server's `magnanix`. That covers both
builds and downloads, but paths signed by cache.nixos.org are skipped, so in practice it pushes the host's own
builds and the unfree packages. On fortuna, muninn and huginn that includes what they build for magnus as
[remote builders](remote-builders.md). On NixOS they are the `attic-watch-store-<server>` systemd services; on macOS
the `org.nixos.attic-watch-store-<server>` launchd daemons, which log to `/var/log/attic-watch-store-<server>.log`
(rotated by `newsyslog`).

- **Server names:** the same names the host pulls from (the Tailscale names on hosts with the `tailscale` aspect).
  On a server, the watchers start after its own `atticd.service`.
- **Tokens:** one per server, since each atticd signs its own: `hosts/<host>/attic_push_token` for muninn's cache
  and `hosts/<host>/attic_push_token_huginn` for huginn's (each server's `pushTokenName`), decrypted under
  `/run/nix-secrets/secrets/hosts/<host>/` (root only). The watchers' client config is generated in the Nix store,
  lists every server the host has a token for, and reads the tokens from those files, so nothing runs `attic login`, and the users' own `~/.config/attic` is
  untouched.
- **Server away:** if the server can't be reached when it starts, the watcher exits and is restarted: systemd
  backs off from 10 s to 10 min, launchd retries every minute. A rejected token doesn't stop it; each push
  fails with an error in the log (`journalctl -u attic-watch-store-muninn` on NixOS). One server being away
  doesn't affect the other's watcher.
- **Pushing by hand:** the aspect also links the watchers' client config to `/etc/attic-push/attic/config.toml`,
  so root can push without `attic login`: `sudo env XDG_CONFIG_HOME=/etc/attic-push "$(command -v attic)" push
  muninn:magnanix <path>` (or `huginn:magnanix`). `update-all-magnanix` pushes tenabrae's build to every server in
  that file this way. `watch-store` only pushes paths
  that become valid while it runs, so a path it missed (a stalled watcher, a restart) has to be pushed like this.
- **No token yet:** nix-secrets fails evaluation when an enabled secret has no file in the storage, so a server's
  watcher and its secret only exist once `amatos/secrets` has the host's token for it. Until then each build
  prints an `attic.push: no hosts/<host>/attic_push_token... ` warning for that server, and the rest of the host builds and
  switches as usual.

To set it up for a host:

1. On the server (muninn, or huginn), mint a push token for the host:

   ```sh
   atticd-atticadm make-token --sub <host> --validity "1y" --pull magnanix --push magnanix
   ```

2. Add `hosts/<host>/attic_push_token` (muninn) or `hosts/<host>/attic_push_token_huginn` (huginn) to
   `modules/den/_secrets-registry.nix` (recipient `host_<host>`) if it isn't there, and store the token (just the
   token, no quotes or `Bearer`):

   ```sh
   secrets edit hosts/<host>/attic_push_token          # muninn's cache
   secrets edit hosts/<host>/attic_push_token_huginn   # huginn's cache
   ```

3. Push `amatos/secrets`, run `nix flake update secrets`, commit, and switch the host. The warning goes away and
   the watcher starts.

The token expires after a year. To replace it, mint a new one and repeat steps 2 and 3. On NixOS the switch restarts
the watcher; on macOS restart it by hand with
`sudo launchctl kickstart -k system/org.nixos.attic-watch-store-<server>`.
