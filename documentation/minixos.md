# minixos: installing NixOS over SSH

`minixos` (`modules/hosts/minixos/minixos.nix`) is the smallest NixOS that
[nixos-anywhere](https://github.com/nix-community/nixos-anywhere) can install on a Linux machine you can already
SSH into. It replaces whatever the machine runs, then leaves it ready for a full magnanix host configuration.

There are two outputs, one per architecture: `minixos-x86_64` and `minixos-aarch64`. They are plain
`nixosSystem`s, not Den hosts, so they skip `base` and keep the closure small. Both evaluate and build without a
target machine.

| What     | minixos                                                                                                         |
| -------- | --------------------------------------------------------------------------------------------------------------- |
| Boot     | UEFI only, systemd-boot (the same as `base`)                                                                    |
| Disk     | GPT: 1 GiB ESP at `/boot`, then btrfs (zstd, noatime) with `/`, `/home`, `/nix` and a 4 GiB swapfile in `/swap` |
| Hardware | `modules/hosts/minixos/facter.json` from nixos-facter if present, otherwise the generic all-hardware profile    |
| Network  | DHCP on every interface                                                                                         |
| Logins   | `alberth` (wheel, passwordless sudo) and `root`, both by alberth's SSH keys only                                |
| Nix      | flakes on, and `root` and `@wheel` trusted, so `nixos-rebuild --target-host` can copy closures in               |

## Target requirements

- x86_64 or aarch64 Linux, booted in **UEFI** mode, with kexec allowed (no Secure Boot lockdown; most
  OpenVZ/LXC containers can't kexec). A machine already running a NixOS installer works too.
- At least 1 GB of RAM (not counting swap) for the kexec installer. 512 MB machines such as tenabrae can't run
  it.
- SSH as `root`, or as a user with passwordless sudo, using a key from your agent.
- Outbound internet to download the kexec image, unless you pass a local one with `--kexec`.
- One disk that can be wiped. **disko destroys everything on the disk it is given.**

## Installing

1. Find the target disk (`lsblk -o NAME,SIZE,MODEL` and `ls -l /dev/disk/by-id/` on the target), then set `disk`
   in `minixos.nix` to its `/dev/disk/by-id/...` path. The default is `/dev/sda`. Don't commit this edit.
2. Optional, but recommended so magnanix secrets decrypt on the first full switch: stage a pre-generated
   SSH host key (see [Secrets](secrets.md)).

   ```sh
   staging="$(mktemp -d)"
   install -d -m 755 "$staging/etc/ssh"
   ssh-keygen -t ed25519 -N "" -C "root@<host>" -f "$staging/etc/ssh/ssh_host_ed25519_key"
   ```

   Keep the private half in 1Password. Add its age form (`ssh-to-age`) to `.sops.yaml` in `amatos/secrets` as
   `host_<host>` later, when the real host is created.
3. From the dev shell (`nix develop`, which provides `nixos-anywhere`), run:

   ```sh
   nixos-anywhere \
     --flake .#minixos-x86_64 \
     --generate-hardware-config nixos-facter modules/hosts/minixos/facter.json \
     --kexec https://github.com/nix-community/nixos-images/releases/download/nixos-26.05/nixos-kexec-installer-noninteractive-x86_64-linux.tar.gz \
     --extra-files "$staging" \
     --target-host root@<address>
   ```

   - Use `minixos-aarch64` and the `aarch64-linux` kexec tarball for ARM targets.
   - Leave out `--extra-files` if you skipped step 2. sshd then generates its own host key.
   - `--kexec` pins an installer close to minixos's nixpkgs (the stable release, like the servers; switch the URL
     to `nixos-26.11` once nix-community/nixos-images publishes it). The default (older) installer's udevd can race disko's
     newer `udevadm settle` (see the note in `pkgs/nixostron-vm.sh`).
   - The closure is built locally, which on magnus means on the [remote builders](remote-builders.md). Add
     `--build-on remote` to have the target build it instead.
   - Logging in as a sudo user (`--target-host user@<address>`) works too.

   `facter.json` is gitignored. nixos-anywhere adds it with `git add --intent-to-add --force`, so the flake
   sees it during the install. Afterwards, unstage it with `git rm --cached modules/hosts/minixos/facter.json`.

4. When the machine reboots, log in with `ssh alberth@<address>`.

## Turning it into a magnanix host

1. Create the host from `modules/hosts/templates/_nix_template.nix` (see
   [Adding hosts and users](adding-hosts-and-users.md)).
2. Move `facter.json` into `modules/hosts/<host>/`, and set `hardware.facter.reportPath = ./facter.json;` in the
   host's `nixos` block. Or generate a `_hardware-configuration.nix` there instead.
3. Include `den.aspects.disko`, and declare **the same disk layout** as minixos: copy its `disko.devices`
   block with the real `/dev/disk/by-id` path. A different layout won't match the existing file systems, and the
   switch will fail to mount them.
4. Add `host_<host>` (the staged public key, or the generated one from `ssh-keyscan -t ed25519 <address>`, through
   `ssh-to-age`) to `.sops.yaml` in `amatos/secrets`, give it a `hosts/<host>.yaml` rule and add it to the common
   files it uses, run `sops updatekeys` on those, push `amatos/secrets` and run `nix flake update secrets`.
5. Switch it remotely:

   ```sh
   nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#<host> --target-host alberth@<address> --sudo
   ```

   The host's `openssh` aspect turns root login off, and `base` sets the hostname and the rest of the system.
