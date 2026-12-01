# mjolnir: headless server

`mjolnir` (`modules/hosts/mjolnir/mjolnir.nix`) is a physical x86_64 machine running NixOS. It runs no
services yet beyond Tailscale, SSH and certbot.

| What     | mjolnir                                                                                                  |
| -------- | -------------------------------------------------------------------------------------------------------- |
| Boot     | UEFI, systemd-boot (from `base`)                                                                         |
| Disk     | disko (`_disk-config.nix`): GPT, 1 GiB ESP at `/boot`, ext4 root. No LUKS, so it boots unattended        |
| Users    | `alberth` (primary) and `nixos` (admin; see [The nixos user](#the-nixos-user))                           |
| Network  | Tailscale; SSH (keys only)                                                                               |
| TLS      | certbot (LuaDNS) for `mjolnir.home.matos.cc` and `mjolnir.ts.matos.cc`                                   |

## The nixos user

`modules/users/nixos/nixos.nix` defines a second admin account, `nixos`, only on mjolnir:

- **SSH:** alberth's keys (`den.aspects.alberth.meta.authorizedKeys`).
- **sudo:** like every user, it's in `wheel` with passwordless sudo (the `sudo` aspect in `base`).
- **Password:** `common/nixos_password`, a yescrypt hash (`mkpasswd -m yescrypt`).
- **Shell:** Nix's zsh.

## Secrets

Edit with `secrets edit <name>` from the dev shell (see [Secrets](secrets.md#editing)):

| Secret                  | Value                            |
| ----------------------- | -------------------------------- |
| `common/nixos_password` | the `nixos` user's yescrypt hash |

mjolnir also decrypts `common/alberth_password`, `common/certbot_luadns` and
`common/github_secrets_repo_access_token`, all with its SSH host key, `host_mjolnir` in
`modules/den/_secrets-registry.nix`.

**Until the file exists the host still builds**, with a warning: without `common/nixos_password`, the `nixos`
account has SSH keys only. That keeps CI's evaluation of every host passing before the secret is created.

## Installing

1. Generate mjolnir's SSH host key off the machine, and keep the private half in 1Password:

   ```sh
   staging="$(mktemp -d)"
   install -d -m 755 "$staging/etc/ssh"
   ssh-keygen -t ed25519 -N "" -C "root@mjolnir" -f "$staging/etc/ssh/ssh_host_ed25519_key"
   ```

2. Put the public half in place of the `host_mjolnir` placeholder in `modules/den/_secrets-registry.nix`. Create
   the secret above, run `secrets rekey`, push `amatos/secrets` and run `nix flake update secrets`.
3. Set the system drive's `/dev/disk/by-id/...` path in `modules/hosts/mjolnir/_disk-config.nix`
   (`ls -l /dev/disk/by-id/` on the machine).
4. Install, either way:
   - **nixos-anywhere** (from the dev shell, with the machine booted into any Linux you can SSH into as root,
     such as the NixOS installer; see [minixos](minixos.md#target-requirements) for what the target needs).
     mjolnir has its own disko layout, so install it directly instead of going through minixos:

     ```sh
     nixos-anywhere \
       --flake .#mjolnir \
       --generate-hardware-config nixos-generate-config modules/hosts/mjolnir/_hardware-configuration.nix \
       --extra-files "$staging" \
       --target-host root@<address>
     ```

   - **By hand** from the NixOS installer: the steps are in the header of `mjolnir.nix`.

5. Commit the generated `_hardware-configuration.nix` (it replaces the placeholder).

After that, `deploy-magnanix` on mjolnir or `update-all-magnanix` from magnus keeps it up to date.
