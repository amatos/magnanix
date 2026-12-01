# Test VMs

## Testing changes on darwintron

`darwintron` is a disposable [Tart](https://tart.run) VM on `magnus` for trying a change before it lands. It is
deliberately minimal: to test something, add its aspect to `modules/hosts/virtual/darwintron.nix` on a branch. Its primary
user is `ephemeral`, whose secrets hold fake values, and it can't read `common.yaml` or `alberth.yaml`.

Run these inside `nix develop` on `magnus`. Only committed code is tested.

```sh
darwintron-vm seed                # once: macOS, Determinate Nix and the ephemeral user
darwintron-vm baseline            # after main moves: the seed with main applied
darwintron-vm test my-branch      # switch a clone to my-branch, check, reboot, roll back, delete
darwintron-vm test my-branch --fresh   # from the seed, as a first install (nothing to diff or roll back)
darwintron-vm test my-branch --keep    # keep the VM afterwards; then `ssh` and `destroy`
```

A failed test keeps its VM for inspection. `darwintron-vm ssh` opens a shell on it and `darwintron-vm destroy`
deletes it. Each test checks the canary secrets, the login shell and the hostname, and prints an `nvd` diff when
starting from the baseline.

The VM keeps one identity however often it is rebuilt. `bootstrap/darwintron/` in `amatos/secrets` holds its
private keys (`host_key`, `user_key`, `access_key`), encrypted to the YubiKeys and `alberth_magnus`. The script
takes them from the storage the ref's `flake.lock` pins, decrypts them on `magnus` with
`~/.config/sops-nix/key.txt`, derives the public halves with `ssh-keygen -y`, pipes them in over SSH before
activation, and removes them before saving an image, so neither image contains them. It checks the keys against
`host_darwintron` and `ephemeral_darwintron` in the ref's `modules/den/_secrets-registry.nix`. The guest has no
GitHub token for the private `secrets` input, so the script also sends that storage to `~/Developer/secrets` and
applies with `--override-input secrets path:…`.

The image is pinned by digest at the top of `pkgs/darwintron-vm.sh`. YubiKeys, 1Password, the App Store and audio
hardware can't be tested in the VM.

## Testing changes on nixostron

`nixostron` is a disposable, headless NixOS VM, built for whichever architecture the machine running it has:
`nixostron-aarch64` under Tart on `magnus`, and `nixostron-x86_64` under QEMU on `muninn` (or any x86_64 NixOS host
with KVM). Each has a stable twin, `nixostron-stable-aarch64` and `nixostron-stable-x86_64`, on the stable release the
servers track (see [Channel versions](architecture.md#channel-versions)); pass `--stable` to `nixostron-vm test` to
use it. All four hosts share `den.aspects.nixostron` in `modules/hosts/virtual/nixostron.nix`; to test something, add
its aspect there on a branch. Its disk is described with [disko](https://github.com/nix-community/disko) (GPT, a 1 GiB
ESP at `/boot`, ext4 root on `/dev/vda`). The only way in is SSH as `ephemeral` with the access key.

Run these inside `nix develop`. Only committed code is tested.

On `magnus`, the workflow matches darwintron's. The seed is a stock Ubuntu image; [nixos-anywhere](https://github.com/nix-community/nixos-anywhere)
kexecs from it into the NixOS installer, partitions the disk with disko and installs. magnus can't build Linux,
so the guest builds its own system (`--build-on remote`); nearly everything comes from the binary cache. The
script adds muninn's [Attic cache](binary-cache.md) (as `muninn.ts.matos.cc`, reached through magnus) to the
installer's `nix.conf`, so the guest substitutes what CI has built instead of compiling it.

The installer comes back from the kexec on a new address (it asks macOS's DHCP server for a lease by DUID, where
Ubuntu used its MAC), so the script reads it from `/var/db/dhcpd_leases` and runs the rest of the install
against it.

```sh
nixostron-vm seed                 # once: stock Ubuntu with the access key
nixostron-vm baseline             # after main moves: the seed with main installed by nixos-anywhere
nixostron-vm test my-branch       # switch a clone to my-branch, check, reboot, roll back, delete
nixostron-vm test my-branch --fresh    # install my-branch onto a seed clone with nixos-anywhere
nixostron-vm test my-branch --keep     # keep the VM afterwards; then `ssh` and `destroy`
nixostron-vm test my-branch --stable   # test nixostron-stable-aarch64 (add --fresh for a clean install)
```

The baseline is installed from `main` on unstable, so `--stable` alone switches a clone of it back to the stable
release. That's what a server would never do, so use `--stable --fresh` when the result matters.

On `muninn` (and later `fortuna`), each test is a fresh build, so there is no seed, baseline or rollback:

```sh
nixostron-vm test my-branch           # nixos-rebuild build-vm, boot, check, reboot, check, delete
nixostron-vm test my-branch --disko   # the same on disko's vmWithDisko, which boots the real disk layout
nixostron-vm test my-branch --keep    # keep the VM afterwards (SSH on localhost:2222); then `ssh` and `destroy`
nixostron-vm test my-branch --stable  # test nixostron-stable-x86_64, the way the servers get my-branch
```

A failed test keeps its VM for inspection. Each test checks that the system reaches `running` with no failed units,
both canary secrets decrypt, the hostname and login shell are right, and sshd refuses passwords. On `magnus` a
test from the baseline also prints `nix store diff-closures`, and skips the rollback when the ref builds the
baseline's own system (as `test main` does), since there is no new generation to undo.

The VM keeps one identity however often it is rebuilt. `bootstrap/nixostron/` in `amatos/secrets` holds its host
key, `ephemeral`'s age key and the access key, encrypted to the YubiKeys, `alberth_magnus` and `alberth_muninn`.
The script takes them from the storage the ref's `flake.lock` pins and decrypts them on the host with
`~/.config/sops-nix/key.txt` (or the plugged-in YubiKeys where there's no such key, as on fortuna). It derives the
public halves with `ssh-keygen -y`, checks them against `host_nixostron` and `ephemeral_nixostron` in the ref's
`modules/den/_secrets-registry.nix`, and puts the keys in `/var/lib/nixostron-keys` on the guest: via
nixos-anywhere's `--extra-files` or SSH on Tart, and as a read-only QEMU share on muninn. The `nixostron-keys`
activation script installs them before nix-secrets runs, and the Tart script removes them before saving an image.
Builds on the host (QEMU, nixos-anywhere) fetch the private `secrets` input with the host's own GitHub token; a
switch on the guest gets a copy of the storage and `--override-input secrets path:…`.

`nix flake check` on a Linux machine also builds the nixostron host for its architecture.

The Ubuntu image is pinned by digest at the top of the Tart section of `pkgs/nixostron-vm.sh`. Next to it,
`kexec_image` picks the installer nixos-anywhere kexecs into. Keep it on the NixOS release closest to this flake's
nixpkgs: disko's script uses `udevadm` from our nixpkgs, and against an older installer's udevd its
`udevadm settle` returns at once, so `mkfs` fails on a missing `/dev/disk/by-partlabel/...` link. nixos-anywhere's
own default (nixos-25.05) is too old for that reason.
