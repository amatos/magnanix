# Adding hosts and users

## Adding a host

To put NixOS on a Linux machine you can already reach over SSH, install [minixos](minixos.md) with
nixos-anywhere first, then follow these steps and switch it to the new host remotely.

1. Copy `modules/hosts/templates/_darwin_template.nix` or `_nix_template.nix` to
   `modules/hosts/<hostname>/<hostname>.nix`.
2. Replace `CHANGE_HOSTNAME` and `CHANGE_USERNAME`, and set the platform and `system.stateVersion`. For alberth,
   remove the template's `users.CHANGE_USERNAME = { };` (keep the host's entry, `= { }` if nothing else is in it) and
   add the host to `den.users.alberth.hosts` in `modules/users/alberth/alberth.nix` instead.
3. For secrets, add the host's SSH host key as age (`ssh-to-age`) as `host_<hostname>` (and the user's
   per-machine age key as `<user>_<hostname>`) to `.sops.yaml` in `amatos/secrets`, give the host a
   `hosts/<hostname>.yaml` rule, add the keys to the common and user files the host uses, run `sops updatekeys`
   on those, push `amatos/secrets` and run `nix flake update secrets`. See [Secrets](secrets.md).
4. Adjust the host's apps in `den.aspects.<hostname>` (see [Features](architecture.md#features)). The templates start
   with a default set: `_1password`, `browsers`, `fonts`, `ghostty`, `openssh`, `audio` and `zed`, plus `bluetooth` on
   NixOS. On a desktop where alberth is the main user, include `alberth.macDesktop` or `alberth.linuxDesktop` from
   `den.aspects.<hostname>.provides.alberth` for alberth's usual GUI apps. If a YubiKey
   stays plugged into it, [make its SSH key](ssh.md#yubikey-ssh-keys) too.
5. On NixOS, put the machine's generated `hardware-configuration.nix` next to the host file, in
   `modules/hosts/<hostname>/`, as `_hardware-configuration.nix`. The leading `_` stops import-tree loading
   it as a flake module. Import it from the host's `nixos` block (see `muninn/muninn.nix`). The boot loader comes from `base`
   (`systemdBoot`). A board without UEFI, such as a Raspberry Pi, overrides it instead; `tenabrae/tenabrae.nix`
   boots an SD image through U-Boot and extlinux, and needs no hardware configuration.
6. Add the host to `default_hosts` in `modules/users/alberth/scripts/update-all-magnanix`. Every real host
   belongs there; only the test VMs (darwintron, nixostron), minixos and CI's ephemeral machines are left out. The script's
   tests check the list against `modules/hosts`. A host too small to evaluate the flake also goes in
   `build_here_hosts`, so the script builds it elsewhere instead of running `deploy-magnanix` on it.
7. New files must be tracked by git for flakes to see them (`git add` them).

## Adding a user

1. Copy `modules/users/_user_template/` to `modules/users/<username>/`.
2. Replace `CHANGE_USERNAME` and set `home.stateVersion`.
3. Add the user to a host: in the host file's `den = { ... };` block, `hosts.<system>.<host>.users.<username> = { };`.
   For a user on several hosts, list them once in the user's file instead, as alberth does:
   `den.users.<username>.hosts = [ "<host>" ];`.
4. Include `den.batteries.host-aspects` if the user should get the `homeManager` parts of the host's apps.
5. Optionally add a `meta` set (see [User metadata](architecture.md#user-metadata)) and include features from `modules/packages/`.
   Every user gets Starship's default prompt; for a custom one, set `programs.starship.settings` in a user aspect (see
   `modules/users/alberth/configs/starship.nix` and [Shells](shells.md)).
6. For secrets, add the user's per-machine age key to `.sops.yaml` in `amatos/secrets` as `<username>_<host>`,
   with a rule for `users/<username>.yaml`, and create the user's secrets there (see [Secrets](secrets.md)).
7. If the user uses a YubiKey (gpg, ykman, age-plugin-yubikey) on NixOS, add `"pcsc"` to their
   `users.users.<username>.extraGroups` (see [YubiKey](yubikey.md)).
