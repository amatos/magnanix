# fortuna: the AMD desktop

`fortuna` (`modules/hosts/fortuna/fortuna.nix`) runs KDE Plasma 6, mostly for Steam games, and is magnus's first-choice
[remote builder](remote-builders.md).

## Disks

NixOS owns the Samsung 980 PRO (`_disk-config.nix`): a 1 GiB ESP at `/boot`, then btrfs with `/`, `/home`, `/nix` and a
16 GiB swapfile. The second drive, a Samsung 970 EVO Plus, is reserved for Windows 11 and must never be declared there:
disko wipes every disk it is given.

The disk isn't encrypted, so that fortuna boots, and [falls back from a bad
generation](applying.md#recovering-from-a-bad-generation), without anyone there. Its YubiKey can't unlock a disk
without a touch. Anyone who has the drive can read it.

## Reinstalling

> [!WARNING]
> An install made with the earlier LUKS layout can't boot a generation built from the current one: the root partition
> it looks for doesn't exist. Don't deploy to such an install (`update-all-magnanix` includes fortuna by default);
> reinstall it instead.

1. Back up what the wipe would lose, to another machine:
   - `/etc/ssh/ssh_host_ed25519_key{,.pub}`, to 1Password. It's `host_fortuna`, the key fortuna's
     [secrets](secrets.md) are encrypted to, including alberth's login password.
   - `/home/alberth`. Check `~/src` and `~/Developer` for unpushed work.
   - Optionally `/var/lib/tailscale` (its Tailscale identity) and `/etc/letsencrypt` (its certificates).
2. From the dev shell on magnus, stage the host key and install. This wipes the 980 PRO:

   ```sh
   staging="$(mktemp -d)"
   install -d -m 755 "$staging/etc/ssh"
   # copy the host key pair from 1Password into $staging/etc/ssh/ssh_host_ed25519_key{,.pub}
   chmod 600 "$staging/etc/ssh/ssh_host_ed25519_key"
   nixos-anywhere --flake .#fortuna --extra-files "$staging" alberth@fortuna
   ```

3. Delete `$staging`, restore `/home/alberth`, and reboot once without touching anything to check that it comes back
   on its own.

To install from the NixOS installer instead, follow the steps in `fortuna.nix`.
