# mjolnir: authentik server

`mjolnir` (`modules/hosts/mjolnir/mjolnir.nix`) is a physical x86_64 machine running NixOS. Its main job is
[authentik](https://goauthentik.io), the identity provider (SSO, OAuth2/OIDC, SAML, LDAP), served at
`https://auth.home.matos.cc`.

| What     | mjolnir                                                                                                  |
| -------- | -------------------------------------------------------------------------------------------------------- |
| Boot     | UEFI, systemd-boot (from `base`)                                                                         |
| Disk     | disko (`_disk-config.nix`): GPT, 1 GiB ESP at `/boot`, ext4 root. No LUKS, so it boots unattended        |
| Users    | `alberth` (primary) and `nixos` (admin; see [The nixos user](#the-nixos-user))                           |
| Network  | Tailscale; SSH (keys only); nginx on 80/443                                                              |
| TLS      | certbot (LuaDNS) for `mjolnir.home.matos.cc`, `mjolnir.ts.matos.cc` and `auth.home.matos.cc`             |

## authentik

`den.aspects.authentik` (`modules/packages/authentik.nix`) runs authentik from the upstream
[authentik-nix](https://github.com/nix-community/authentik-nix) flake. That module also creates authentik's
PostgreSQL database on the host.

- **nginx** answers on `local.authentik.host` (`auth.home.matos.cc`), redirects HTTP to HTTPS, and proxies to
  authentik over loopback. authentik's own ports (9000/9443) stay closed in the firewall.
- **Certificate:** nginx reads certbot's copy in `/etc/letsencrypt-certs/auth.home.matos.cc/`, so it joins the
  `cert-readers` group. nginx can't start until the first certificate is issued, so on a new host it fails and
  hits its start limit first. The certbot issue and renew services clear that failure and reload (or start)
  nginx when they finish, so it comes up on its own once the certificate exists.
- **DNS:** `auth.home.matos.cc` needs a LAN DNS record pointing at mjolnir. certbot uses DNS-01, so it doesn't
  need that record to issue the certificate.
- **nixpkgs:** authentik-nix is the one input that doesn't follow our nixpkgs (`autoFollow = false`, also for
  its Python build inputs). Its README warns that a different nixpkgs can break authentik's Python
  dependencies.
- **First login:** browse to `https://auth.home.matos.cc/if/flow/initial-setup/` and set the `akadmin`
  password.

## The nixos user

`modules/users/nixos/nixos.nix` defines a second admin account, `nixos`, only on mjolnir:

- **SSH:** alberth's keys (`den.aspects.alberth.meta.authorizedKeys`).
- **sudo:** like every user, it's in `wheel` with passwordless sudo (the `sudo` aspect in `base`).
- **Password:** `common/nixos_password`, a yescrypt hash (`mkpasswd -m yescrypt`).
- **Shell:** Nix's zsh.

## Secrets

Edit with `secrets edit <name>` from the dev shell (see [Secrets](secrets.md#editing)):

| Secret                         | Value                                                                       |
| ------------------------------ | --------------------------------------------------------------------------- |
| `hosts/mjolnir/authentik_env`  | `AUTHENTIK_SECRET_KEY=<openssl rand -base64 60 \| tr -d '\n'>`, plus any other `AUTHENTIK_*` settings |
| `common/nixos_password`        | the `nixos` user's yescrypt hash                                            |

mjolnir also decrypts `common/alberth_password`, `common/certbot_luadns` and
`common/github_secrets_repo_access_token`, all with its SSH host key, `host_mjolnir` in
`modules/den/_secrets-registry.nix`.

**Until the files exist the host still builds**, with a warning for each missing one:

- without `hosts/mjolnir/authentik_env`, authentik, nginx and the firewall ports are all off;
- without `common/nixos_password`, the `nixos` account has SSH keys only.

That keeps CI's evaluation of every host passing before the secrets are created.

## Installing

1. Generate mjolnir's SSH host key off the machine, and keep the private half in 1Password:

   ```sh
   staging="$(mktemp -d)"
   install -d -m 755 "$staging/etc/ssh"
   ssh-keygen -t ed25519 -N "" -C "root@mjolnir" -f "$staging/etc/ssh/ssh_host_ed25519_key"
   ```

2. Put the public half in place of the `host_mjolnir` placeholder in `modules/den/_secrets-registry.nix`. Create
   the two secrets above, run `secrets rekey`, push `amatos/secrets` and run `nix flake update secrets`.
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
6. Add a LAN DNS record for `auth.home.matos.cc`, then open the initial-setup flow (see [authentik](#authentik)).

After that, `deploy-magnanix` on mjolnir or `update-all-magnanix` from magnus keeps it up to date.
