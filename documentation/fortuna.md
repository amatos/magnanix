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

1. Back up what the wipe would lose, to another machine:
   - `/etc/ssh/ssh_host_ed25519_key{,.pub}`, to 1Password. It's `host_fortuna`, the key fortuna's
     [secrets](secrets.md) are encrypted to, including alberth's login password.
   - `/home/alberth`. Check `~/src` and `~/Developer` for unpushed work.
   - Optionally `/var/lib/tailscale` (its Tailscale identity) and `/etc/letsencrypt` (its certificates).
2. Write the [NixOS minimal installer](https://nixos.org/download/) to a USB stick and boot fortuna from it in UEFI
   mode. On its console, set a temporary password with `passwd` and get the address with `ip -4 addr`.

   Don't point nixos-anywhere at the running fortuna instead. It then starts its own installer with kexec, and when
   that was tried fortuna never came back: no picture and no network until it was power-cycled.
3. From the dev shell on magnus, on an up-to-date `main`, stage the host key and install. This wipes the 980 PRO:

   ```sh
   staging="$(mktemp -d)"
   install -d -m 755 "$staging/etc/ssh"
   # copy the host key pair from 1Password into $staging/etc/ssh/ssh_host_ed25519_key{,.pub}
   chmod 600 "$staging/etc/ssh/ssh_host_ed25519_key"
   nixos-anywhere --flake .#fortuna --extra-files "${staging:?}" nixos@<address>
   ```

   `:?` stops the command if `$staging` is unset. With an empty path, nixos-anywhere installs without the host key.
4. Remove the USB stick and delete `$staging`.
5. Unless `/var/lib/tailscale` was restored, delete the old fortuna in the Tailscale admin console, run
   `sudo tailscale up` on fortuna, then run the "Tailscale sync" workflow in `dns-matos-cc` to update
   `fortuna.ts.matos.cc`. Pushing to the Attic caches fails until fortuna is logged in.
6. Check that `fortuna.home.matos.cc` resolves. It comes from the fixed IP and local DNS record on fortuna's client
   entry in UniFi.
7. Restore `/home/alberth`, and reboot once without touching anything to check that it comes back on its own.

To install from the installer's own console instead, follow the steps in `fortuna.nix`.
