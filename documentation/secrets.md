# Secrets

Secrets are encrypted with [sops](https://github.com/getsops/sops) and decrypted on the hosts by
[sops-nix](https://github.com/Mic92/sops-nix). The pieces live in two repos:

- **`amatos/secrets`** (private) holds the encrypted sops files and `.sops.yaml`, which says who can decrypt each
  file. magnanix reads it as its `secrets` flake input (`flake = false`). Keep a clone at `~/Developer/secrets` for
  editing.
- **magnanix** holds the aspects that declare and use the secrets.

The files, all sops YAML with one key per secret:

| File                          | Holds                                                                                                                                    |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `common/<name>.yaml`          | one secret shared between hosts, under the key `<name>`; one file each, so each goes only to the hosts that use it                       |
| `hosts/<host>.yaml`           | one host's secrets; its sops-nix default file (keyed by `hostName`, so both nixostron hosts share one)                                   |
| `hosts/unifi.yaml`            | the UniFi router, which doesn't run Nix: decrypted on an admin's machine and copied over SSH (see [UniFi HE tunnel](unifi-he-tunnel.md)) |
| `users/<user>.yaml`           | a user's Home Manager secrets; the Home Manager default file                                                                             |
| `users/<user>-<feature>.yaml` | a user's secrets for one feature, such as `alberth-espanso-street-address.yaml` (a whole Espanso match file)                             |
| `bootstrap/<vm>.yaml`         | the test VMs' private keys, read only by the [VM scripts](testing-vms.md), never by a host                                               |

## Recipients

`.sops.yaml` in `amatos/secrets` names every key that can decrypt something, and gives each file its list:

- `yubikey<id>`: one age-plugin-yubikey recipient per YubiKey (`age-plugin-yubikey --list`). Every file gets all
  six.
- `host_<host>`: the host's SSH host key as age, `ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub` (or
  `ssh-keyscan -t ed25519 <host> | ssh-to-age`). sops-nix decrypts with the SSH key itself.
- `<user>_<host>`: a per-machine age key for Home Manager, `age-keygen -y ~/.config/sops-nix/key.txt`. Create it
  on each machine with `mkdir -p -m 700 ~/.config/sops-nix && age-keygen -o ~/.config/sops-nix/key.txt` before
  the first switch.

Keep each list to the hosts or users that actually use the file. The rules match paths with or without a leading
directory, so sops finds the right one whether you name `hosts/muninn.yaml` from the clone or a longer path.

## Editing

In the `amatos/secrets` clone, inside its dev shell (`nix develop`), with a YubiKey plugged in:

```sh
sops hosts/muninn.yaml                                       # create or change secrets, in $EDITOR
sops decrypt --extract '["canary"]' hosts/darwintron.yaml    # print one
sops updatekeys hosts/muninn.yaml                            # after changing its recipients in .sops.yaml
```

Run sops from the clone: it finds `.sops.yaml` by looking in the current directory and its parents. The dev shell
sets `SOPS_AGE_KEY_CMD=yubikey-identities`, which prints the plugged-in YubiKeys' identities (the preferred one,
`preferredYubikeySerial` in `modules/den/_variables.nix`, alone when it's there; override with
`YUBIKEY_PREFERRED_SERIAL`). It also has `age`, `age-plugin-yubikey`,
`ssh-to-age` and `openssl`. magnanix's dev shell has the same `sops` setup.

Changes take effect once they're pushed and locked:

1. Commit and push `amatos/secrets`.
2. `nix flake update secrets` in magnanix, and commit `flake.lock`.
3. Deploy.

To try a change before pushing, point the input at the clone:
`apply-configuration --override-input secrets path:$HOME/Developer/secrets`. Use `path:`: as a plain path Nix
would read it as a git repo and skip files that aren't committed yet.

## Adding a secret

1. Add it to the right file with `sops <file>` (for a new file, add a rule to `.sops.yaml` first), then push
   `amatos/secrets` and `nix flake update secrets`.
2. Declare it in the aspect that uses it: system secrets in `os`/`darwin`/`nixos`, user secrets in `homeManager`.
   Secrets in the host's or user's own file need no `sopsFile`; others do:

   ```nix
   den.aspects = {
     my-feature.os.sops.secrets = {
       my_secret = { };
       shared_secret.sopsFile = "${inputs.secrets}/common/shared_secret.yaml";
     };
     alberth.homeManager.sops.secrets.my_user_secret = { };
   };
   ```

   Use the decrypted file at `config.sops.secrets.<name>.path`. To embed a secret in a larger file, use a
   template: `sops.templates.<name>.content` with `${config.sops.placeholder.<secret>}` where the value goes (see
   `modules/packages/mail.nix`).

A declared secret that's missing from its file fails the build (sops-nix checks every file at build time). To
make a feature optional on that, test for the key: sops leaves key names in plain text, so
`lib.hasInfix "\n<key>:" ("\n" + builtins.readFile sopsFile)` works (see `modules/packages/attic.nix`).

## Removing a secret

Remove it from magnanix first, then from the file:

1. Stop declaring it in every aspect, and deploy the hosts that used it. Removing the key while a host still
   declares it would break that host's build at the next `nix flake update secrets`.
2. In `~/Developer/secrets`, delete the key with `sops <file>` (or `git rm` the file, and its `.sops.yaml` rule,
   if it was the only one), commit and push. magnanix picks it up with the next `nix flake update secrets`.

The old ciphertext stays in `amatos/secrets`' history, where the admins' YubiKeys (and the old recipients' keys)
can still decrypt it. If the value is still valid somewhere (a password, an API key), revoke or rotate it there.

## Restarting on change

On NixOS, give a secret or template `restartUnits = [ "<unit>.service" ]` and the unit restarts when the value
changes (atticd, the attic watchers, postfix). nix-darwin's sops-nix has no `restartUnits`: a launchd job picks
up a changed secret the next time it starts.

## How secrets are wired

`modules/den/sops.nix` (in every host's includes) imports sops-nix for darwin, NixOS and Home Manager, and sets
the default files to `hosts/<hostName>.yaml` and `users/<user>.yaml` in the `secrets` input:

- **System:** decrypted during activation with the host's SSH key (`/etc/ssh/ssh_host_ed25519_key`) to
  `/run/secrets/<name>` (`/run/secrets-for-users/…` for `neededForUsers`), and again at boot. Only root can read
  them unless the secret sets `owner`, `group` or `mode`. Templates land in `/run/secrets/rendered/<name>`.
- **Home Manager:** decrypted with `~/.config/sops-nix/key.txt` to `~/.config/sops-nix/secrets/<name>`, at each
  activation and by a user service (a launchd agent on macOS) at login.

Hosts fetch the private input with the [GitHub token](#github-token-for-nix); CI with its own,
`SECRETS_REPO_TOKEN`. The test VMs have neither: their scripts send a copy of the locked storage and pass
`--override-input secrets path:<copy>`.

## alberth's password

`alberth`'s login password on NixOS is `alberth_password` in `common/alberth_password.yaml`, a yescrypt hash used
as `users.users.alberth.hashedPasswordFile`. It is declared with `neededForUsers`, so it is decrypted before the
accounts are created. Generate the hash with `nix shell nixpkgs#mkpasswd -c mkpasswd -m yescrypt` and paste it in
with `sops common/alberth_password.yaml`. Any NixOS host `alberth` is on must be one of its recipients.

The flake's password takes priority. `base` sets `users.mutableUsers = false` on every NixOS host, so each switch
resets the password and `passwd` can't change it. Every user on a NixOS host therefore needs a password option or
SSH keys; `ephemeral` has the throwaway password `ephemeral` and darwintron-vm's access key (which nixostron-vm
uses too). macOS passwords are never managed here: nix-darwin has no password option, and
changing one with `dscl` breaks the login keychain and the FileVault token.

The password is for logging in, not for `sudo`. The `sudo` aspect (included by `base`) replaces sudo with sudo-rs
on NixOS, adds every user on the host to `wheel`, and sets `security.sudo-rs.wheelNeedsPassword = false` (the
NixOS default is `true`), so `wheel` members run sudo without a password. On macOS it enables Touch ID for sudo
instead.

## GitHub token for Nix

`github_secrets_repo_access_token` in `common/github_secrets_repo_access_token.yaml` is a fine-grained GitHub
token with read-only *Contents* access to the private `amatos/secrets` repo. The `nix-access-tokens` aspect (on
magnus, muninn, fortuna, tenabrae and huginn) renders it as `access-tokens = github.com=<token>` in a template
readable by root and the admin group (`wheel`, or `admin` on macOS), which the Nix config `!include`s. It lets
those hosts fetch the private repo and lifts GitHub's rate limit for anonymous requests. Nix skips the `!include`
when the file is missing or unreadable, so other users (such as `nix-ssh` for remote builds) and a host that
hasn't decrypted it yet still work, just without the token. CI uses its own copy, the `SECRETS_REPO_TOKEN`
Actions secret.

To rotate it: create a new token on GitHub, replace the value with
`sops common/github_secrets_repo_access_token.yaml`, push and lock it, update `SECRETS_REPO_TOKEN`, deploy, then
revoke the old token.

## History

From 2026-11-22 to December 2026 the hosts used [nix-secrets](https://github.com/unnamed-systems/nix-secrets)
instead, with one age file per secret in `amatos/secrets`. The experiment worked, but the hosts went back to the
well-known sops-nix toolkit for stability and longevity, keeping the private repo (the fallback in §8 of
[NIX_SECRETS_PLAN.md](NIX_SECRETS_PLAN.md), which records that migration).
