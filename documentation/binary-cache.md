# Binary cache

`muninn` and, as its fallback, `huginn` each run an [Attic](https://github.com/zhaofengli/attic) binary cache
server, from `den.aspects.attic.server` (`modules/packages/attic.nix`). The two caches are independent: each has
its own signing key, token key and storage, and every pushing host pushes to both, so huginn's only holds what was
pushed after it was set up (see [huginn](huginn.md#bringing-up-huginns-cache)). The servers and their order are in
`modules/den/_home-servers.nix`. The rest of this page describes muninn's; huginn's is the same with its own name.

Each server serves port 8080 (open in its firewall) under two names: `<host>.home.matos.cc` on the LAN and
`<host>.ts.matos.cc` over Tailscale. It rejects requests addressed to any
other name, such as an IP address. The URLs it hands out (for `attic push`, for example) use whichever of the two
names the client used, so a client off the LAN can use the Tailscale name throughout. The data lives in
`/var/lib/atticd/storage`. The database is a local PostgreSQL database, `atticd`, reached over its Unix socket.
atticd logs in with peer auth, which means PostgreSQL trusts the Unix user the process runs as. The database used to
be SQLite, which takes one writer at a time. Under concurrent pushes and downloads it failed with "database is
locked". See [Moving from SQLite to PostgreSQL](#moving-from-sqlite-to-postgresql). Objects that were neither pushed nor downloaded in the last 3 months
are garbage-collected.

Switching `muninn` restarts atticd, so the cache can be unavailable for a minute or two (clients use huginn's
meanwhile). On SIGTERM atticd waits for
open transfers to finish, so its stop timeout is cut from systemd's 90 s to 10 s: a client mid-download would
otherwise keep the cache down for the full 90 s before atticd is killed anyway. Transfers cut off by the restart are
retried (`attic watch-store`) or built locally instead (CI's `--fallback`, see [CI](ci.md)).

The server signs its access tokens with `atticd_env` in `hosts/<host>.yaml`, an environment file that
sets `ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64`. Replacing it invalidates every token issued with it. To rotate it,
generate a key with `openssl genrsa -traditional 4096 | openssl base64 -A`, paste it in with
`sops hosts/<host>.yaml`, push and lock it (see [Secrets](secrets.md#editing)), and switch the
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

### Moving from SQLite to PostgreSQL

A server set up before the move still has its data in SQLite. The switch points atticd at an empty PostgreSQL
database, so the cache has to be created again. Its contents start empty, and the clients fill it again as they
push. Its signing key is copied over from the old database, so `atticPublicKey` stays the same and no client needs
a change. Tokens keep working: atticd checks them with the key in `atticd_env`, not against the database.

Do muninn first. Do huginn once muninn works, so one cache still has its contents while the other refills. Pick
a time when no CI run is going. On the server:

1. Note the old cache's settings, so you can set them again:

   ```sh
   sudo nix shell nixpkgs#sqlite -c sqlite3 -readonly /var/lib/atticd/server.db \
     'select name, is_public, priority, retention_period from cache'
   ```

2. Switch the server with atticd still running. Don't stop it first: the server substitutes from its own cache,
   and with atticd down the build fails on "Could not connect to server". The switch starts PostgreSQL, creates the
   `atticd` database and user, and restarts atticd on it, which creates its tables. The new database has no
   `magnanix` cache yet, so the server's own watcher fails. The switch reports that as a failed unit and exits with
   status 4, so the new generation isn't added to the boot menu yet.

3. Stop atticd and the watcher, and move the old storage aside. The new database then starts with an empty store,
   and the old files can go later in one step. Nothing was pushed to the new database in between, because it has
   no cache to push to.

   ```sh
   sudo systemctl stop atticd attic-watch-store-<server>
   sudo mv /var/lib/atticd/storage /var/lib/atticd/storage.sqlite
   sudo systemctl start atticd
   systemctl status postgresql atticd
   ```

4. Create the cache again with the admin token (`attic login` as in the setup above, if this machine isn't logged
   in). Set the settings from step 1 with `attic cache configure` if they differ from the defaults:

   ```sh
   attic cache create magnanix --public
   ```

5. Copy the old signing key into the new cache. The key never leaves root's shell:

   ```sh
   sudo systemctl stop atticd
   kp=$(sudo nix shell nixpkgs#sqlite -c sqlite3 -readonly /var/lib/atticd/server.db \
     "select keypair from cache where name = 'magnanix'")
   echo "update cache set keypair = :'kp' where name = 'magnanix';" | sudo -u postgres psql -d atticd -v kp="$kp"
   unset kp
   sudo systemctl start atticd
   ```

   `psql` should print `UPDATE 1`.

6. Check that `attic cache info magnanix` prints the server's `atticPublicKey` from
   `modules/den/_home-servers.nix`. Then push a path by hand (see
   [Pushing to the cache](#pushing-to-the-cache)) and watch `journalctl -u atticd -f` for errors. Then start the
   watcher again (`sudo systemctl start attic-watch-store-<server>`) and switch the server once more, so its new
   generation is added to the boot menu.

To go back, revert the switch, stop atticd, and move `storage.sqlite` back to `storage`. The old `server.db` is
never changed. Once the server has run on PostgreSQL for a while, free the space:

```sh
sudo rm -rf /var/lib/atticd/storage.sqlite /var/lib/atticd/server.db
```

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
  LAN, with Tailscale down, or the server switching) loses a few seconds rather than curl's default 300 s before Nix
  skips the cache. The setting applies to every substituter.
- **Recreating a cache** changes its signing key. Update that server's `atticPublicKey` in
  `modules/den/_home-servers.nix` with the output of `attic cache info magnanix`, or substitution from it fails
  signature checks.

Pulling needs no token because the cache is public. Pushing by hand (`attic push magnanix <path>`) needs
`attic login` with a push token on that machine.

## Browsing the cache

Each server also runs `attic-browser` (`den.aspects.attic.browser`, which the server aspect includes), a read-only
web page on port 8081: <http://muninn.home.matos.cc:8081/> or <http://huginn.home.matos.cc:8081/>, or their
`.ts.matos.cc` names over Tailscale. It shows:

- **Every server's statistics:** for each cache, its object count, their total NAR size and the last push; for the
  server's storage, the NARs and chunks it holds, their uncompressed size, the bytes on disk, and how much
  deduplication and compression saves. The page fetches each other server's numbers under the same kind of name it
  was opened with, so a server that's down shows as unreachable while the rest still load.
- **A cache's contents:** its store paths, 100 to a page, filtered by a substring and sorted by push time, last
  access, NAR size or name. Each row has the path's NAR size, its compressed size, when it was pushed and last
  downloaded, and the token subject that pushed it (the host's name for a push token).

Attic has no API that lists a cache, so the page (`modules/packages/attic-browser/attic-browser.py`, standard
library plus psycopg) reads atticd's PostgreSQL database. It connects over the Unix socket as its own role,
`attic-browser`, which may only `SELECT` the columns it shows: never `cache.keypair`, the cache's signing key. The
service grants those as root before it starts. On a new server the grant fails until atticd has created its tables,
and the service retries every 10 s. The page and its JSON API (`/api/stats`, `/api/paths`) have no login. They're
open on the same networks as the cache, which is public anyway, and the API answers any origin so the page can
reach the other server.

On disk is the sum of the chunk files atticd stores; the free space is that of the filesystem holding `/var/lib`.
A path's compressed size is that of its chunks, which other paths can share, so those don't add up to the total.

The `attic-browser` flake check (Linux, needs KVM) runs it in a VM against atticd on PostgreSQL, pushes a path, and
checks the API, the page and that the role can't read the signing key:

```sh
nix build --no-link --print-build-logs .#checks.x86_64-linux.attic-browser
```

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
- **Tokens:** one per server, since each atticd signs its own: `attic_push_token` for muninn's cache and
  `attic_push_token_huginn` for huginn's (each server's `pushTokenName`), in `hosts/<host>.yaml` and decrypted to
  `/run/secrets/` (root only). The watchers' client config is generated in the Nix store, lists every server the host
  has a token for, and reads the tokens from those files, so nothing runs `attic login`, and the users' own
  `~/.config/attic` is untouched.
- **Server away:** if the server can't be reached when it starts, the watcher exits and is restarted: systemd
  backs off from 10 s to 10 min, launchd retries every minute. A rejected token doesn't stop it; each push
  fails with an error in the log (`journalctl -u attic-watch-store-muninn` on NixOS). One server being away
  doesn't affect the other's watcher.
- **Pushing by hand:** the aspect also links the watchers' client config to `/etc/attic-push/attic/config.toml`,
  so root can push without `attic login`: `sudo env XDG_CONFIG_HOME=/etc/attic-push "$(command -v attic)" push
  muninn:magnanix <path>` (or `huginn:magnanix`). `update-all-magnanix` pushes tenabrae's build to every server in
  that file this way. `watch-store` only pushes paths
  that become valid while it runs, so a path it missed (a stalled watcher, a restart) has to be pushed like this.
- **No token yet:** sops-nix fails the build when a declared secret is missing from its file, so a server's
  watcher and its secret only exist once the host's `hosts/<host>.yaml` has its token for it. Until then each
  build prints an `attic.push: no attic_push_token...` warning for that server, and the rest of the host builds
  and switches as usual.

To set it up for a host:

1. On the server (muninn, or huginn), mint a push token for the host:

   ```sh
   atticd-atticadm make-token --sub <host> --validity "1y" --pull magnanix --push magnanix
   ```

2. Store the token (just the token, no quotes or `Bearer`) in the host's file, as `attic_push_token` for
   muninn's cache or `attic_push_token_huginn` for huginn's. For a host with no `hosts/<host>.yaml` yet, add a
   rule for it to `.sops.yaml` first (recipient `host_<host>`):

   ```sh
   sops hosts/<host>.yaml
   ```

3. Push `amatos/secrets`, run `nix flake update secrets`, commit, and switch the host. The warning goes away and
   the watcher starts.

The token expires after a year. To replace it, mint a new one and repeat steps 2 and 3. On NixOS the switch restarts
the watcher; on macOS restart it by hand with
`sudo launchctl kickstart -k system/org.nixos.attic-watch-store-<server>`.
