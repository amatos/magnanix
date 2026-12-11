# Remote builders

magnus (aarch64-darwin) can't build Linux derivations itself, so it sends them to fortuna, or if fortuna is not
available, to muninn and huginn:

- **x86_64-linux** builds natively there.
- **aarch64-linux** builds under QEMU emulation on those x86_64 machines.

If no builder answers, Linux builds on magnus fail. Determinate's Native Linux Builder is disabled (see
below).

With this in place, `nix build .#nixosConfigurations.<host>.config.system.build.toplevel` works on magnus for any
NixOS host, including `tenabrae`, which never builds anything itself. For tenabrae,
[`build-tenabrae`](scripts.md#build-tenabrae) runs that build and prints the store path.

The configuration is in `modules/packages/remote-build.nix`:

- **`den.aspects.remote-build.server`** (fortuna, muninn, huginn) sets up `nix.sshServe` with `ssh-ng`. That creates
  `nix-ssh`, a trusted Nix user whose only command is `nix-daemon --stdio`, and lets only magnus's builder key log
  in as it. It also registers QEMU (`boot.binfmt.emulatedSystems`) on x86_64.
- **`den.aspects.remote-build.client`** (magnus):
  - sets `determinateNix.buildMachines` and `distributedBuilds`, which together write `/etc/nix/machines`;
  - sets `builders-use-substitutes`, so builders download dependencies from the caches themselves instead of
    through magnus;
  - disables Determinate's Native Linux Builder (`determinateNixd.builder.state = "disabled"`).

| Builder   | Systems                            | Order                      |
| --------- | ---------------------------------- | -------------------------- |
| `fortuna` | x86_64-linux, aarch64-linux (QEMU) | first (speed 4, 8 jobs)    |
| `muninn`  | x86_64-linux, aarch64-linux (QEMU) | fallback (speed 1, 4 jobs) |
| `huginn`  | x86_64-linux, aarch64-linux (QEMU) | fallback (speed 1, 4 jobs) |

muninn and huginn have the same speed, so Nix spreads builds between them when fortuna is busy or away. Their
entries come from `modules/den/_home-servers.nix`.

Emulated aarch64 is several times slower than native. That's fine when the heavy parts come from cache.nixos.org
or Attic, as with tenabrae. It's slow if something large misses the cache.

## Native Linux Builder (disabled)

Determinate's Native Linux Builder is turned off on magnus. Don't re-enable it as a fallback.

**It corrupts Linux store paths.** Its VM reads magnus's `/nix/store`, which is case-insensitive APFS. Some Linux
store paths contain names that differ only by case, such as ncurses' `terminfo/L` and `terminfo/l`, systemd's
`SD_BUS_ERROR_MAP.3.gz` and `sd_bus_error_map.3.gz`, or netfilter's `xt_DSCP` and `xt_dscp`. To store both on
magnus, Nix renames one of them (`l~nix~case~hack~1`), and the VM sees the renamed copy. tenabrae's initrd failed
this way, looking for `terminfo/l/linux`.

**It got builds even with fortuna up.** It counts as a local builder, and derivations marked `preferLocalBuild`
(`buildEnv`, `runCommandLocal`, the `write*` helpers) build locally whenever they can. Every NixOS system has many of
these. mjolnir's (now huginn's) `man-paths` was built there, with symlinks pointing at the renamed `~nix~case~hack~1`
names. On mjolnir those names didn't exist, so `mandb.service` failed and the switch was rolled back.

### Cleaning up a path it built

The output path is fixed by the derivation, so Nix keeps reusing a broken copy wherever it's valid. To check a
path, look for links into renamed names:

```sh
find /nix/store/<hash>-man-paths -lname '*~nix~case~hack~*'
```

Delete the path with `sudo nix-store --delete <path>` on magnus, on each host that has it, and from Attic if it
was pushed. A host has to be off the generation that references it first. Then redeploy.

## Attic

Builds done on fortuna and muninn are pushed to Attic by their own `attic.push` watchers. fortuna's watcher only starts
once `amatos/secrets` has `hosts/fortuna/attic_push_token`. To set it up, see "Pushing to the cache" in [Binary
cache](binary-cache.md).

## Keys

- **Client key:** `/etc/nix/builder_ed25519` on magnus, owned by root with mode 600. Its public half is in
  `clientKeys` in `remote-build.nix`. The private half was generated off-host; keep a copy in 1Password. Install it
  with:

  ```sh
  sudo install -m 600 -o root -g wheel builder_ed25519 /etc/nix/builder_ed25519
  sudo install -m 644 -o root -g wheel builder_ed25519.pub /etc/nix/builder_ed25519.pub
  ```

- **Host keys:** each builder's `ssh_host_ed25519_key.pub` is pinned in `remote-build.nix`, base64-encoded as
  `publicHostKey`. Root on magnus doesn't need `known_hosts` entries for them. They are the same keys the hosts
  decrypt their secrets with (`host_fortuna` and `host_muninn`, as age, in `.sops.yaml` in `amatos/secrets`).

## Checking it

```sh
# On magnus, after switching magnus, fortuna and muninn:
sudo ssh -i /etc/nix/builder_ed25519 nix-ssh@fortuna.home.matos.cc   # should hang waiting for the daemon protocol; Ctrl-C
nix store info --store ssh-ng://nix-ssh@fortuna.home.matos.cc        # as root, or via the daemon
nix build --rebuild nixpkgs#legacyPackages.x86_64-linux.hello -L     # should print "building ... on ssh-ng://nix-ssh@fortuna..."
nix build --rebuild nixpkgs#legacyPackages.aarch64-linux.hello -L    # also on fortuna, under QEMU
```
