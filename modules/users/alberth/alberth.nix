# User:      alberth (den.users.alberth, den.aspects.alberth)
# Platforms: nixos, darwin, home-manager
# Purpose:   The hosts alberth is on, their account, metadata and the small tool
#            set that follows them to every host: gpg, direnv, ~/.local/bin scripts,
#            deploy-magnanix, SSH client config, SSH-only GitHub access for git,
#            ~/.editorconfig and the Starship prompt.
#
# Notes:
# - `meta` (identity, SSH keys, GPG key) is read by shared aspects such as git
#   and gpg; see documentation/architecture.md for each attribute.
# - host-aspects forwards the homeManager parts of the host's apps into this
#   home; without it, host aspects only deliver their system-level config.
# - Login shell is Nix's zsh everywhere. macOS needs a dscl postActivation
#   script for this (see below); open a new terminal after the first switch.
# - ~/.ssh/authorized_keys is a real file (mode 600), not a store symlink,
#   because sshd's StrictModes rejects the group-writable store.
# - PAGER and MANPAGER are bat (see documentation/shells.md).
# - LANG is en_US.UTF-8 (home.language.base), the same as base sets system-wide.
# - NixOS password: `alberth_password` (a yescrypt hash) in common/alberth_password.yaml
#   in the `secrets` input.
#   It always wins over `passwd`. macOS passwords are never managed here.
# - Heavier sets are opt-in per host, from den.aspects.<host>.provides.alberth:
#   alberth.dev (language toolchains, gh), alberth.macDesktop (Dock, Mac apps),
#   alberth.linuxDesktop (Linux GUI apps) and alberth.mail.
{ den, inputs, ... }:
let
  # Defined here (rather than read back through `config`) so the same values can
  # be used both as aspect metadata and inside this aspect's own definitions,
  # including attribute names, without risking infinite recursion.
  meta = {
    authorizedKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILfxNl1S0Fvzh2aOAG6FuIwB96eqnUqY1nl2p2jSnTOD internal"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDkzNer1Wht+A3qapGFtp8LzrxamOWbfV1sP4J5lW8qI alberth@darwintron"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIgWB6nLQXyN7qcb23zZt1Nd+4QuaXm78Ye39FnwgNaj IOSinternal@Prompt3"
      # FIDO2 keys in the desktops' YubiKeys (see documentation/ssh.md)
      "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIKTzKnD2gTmRQIJM+bJpvDhhe50SS0S3CMR5bpGY1VIGAAAABHNzaDo= alberth@magnus-yubikey"
      "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIODoSU1eYzipAeSKD0wLDBCW1SD7hqGQnFpduPQ+g4StAAAABHNzaDo= alberth@fortuna-yubikey"
    ];

    email = "alberth@matos.cc";
    fullName = "Alberth Matos";
    gpgKey = "DF4B82FB8E5B6CC6"; # rsa4096/0xDF4B82FB8E5B6CC6
    gpgFingerprint = "4D7722202277A1E5AB82AC73DF4B82FB8E5B6CC6";
    gpgPublicKey = ./DF4B82FB8E5B6CC6.pub.asc;

    username = "alberth";
  };
in
{
  # The hosts alberth has an account on. Den adds them to each one, so host files
  # don't list `users.alberth`. A name that isn't a Den host fails evaluation.
  den.users.alberth.hosts = [
    "fortuna"
    "huginn"
    "magnus"
    "muninn"
    "tenabrae"
  ];

  den.aspects.alberth = {
    inherit meta;

    # OS-level account (users.users.alberth with its home directory) plus
    # home.username / home.homeDirectory for Home Manager.
    includes = [
      den.batteries.define-user

      # Forwards the `homeManager` parts of the host's aspects (the apps listed in
      # each host file's `includes`) into alberth's home. Host aspects only
      # deliver their system-level config on their own.
      den.batteries.host-aspects

      den.aspects.alberth.deployMagnanix
      den.aspects.alberth.editorconfig
      den.aspects.alberth.git
      den.aspects.alberth.scripts
      den.aspects.alberth.ssh
      den.aspects.alberth.starship
      den.aspects.direnv
      den.aspects.gpg
    ];

    # Home Manager configuration for alberth
    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        home = {
          # Set to the release alberth's Home Manager was first set up with
          stateVersion = "26.05";

          # LANG for alberth's shells, on top of the system's (see base.nix).
          # Not LC_ALL, which would override per-command settings like LC_ALL=C.
          language.base = "en_US.UTF-8";

          sessionVariables = {
            # bat as the default pager. Full store path so it works even where
            # bat isn't on PATH. bat itself skips PAGER=bat and falls back to less.
            PAGER = "${lib.getExe pkgs.bat} --color=always";

            # man pages through bat: col strips the overstrike formatting so bat's
            # man syntax can highlight them.
            MANPAGER = "sh -c 'col -bx | ${lib.getExe pkgs.bat} -l man -p'";
          };
        };

        # Everyday Espanso matches (see modules/packages/espanso/espanso.nix).
        # Private repo, so it is cloned with alberth's own credentials; only on
        # hosts that run Espanso.
        magnanix.espanso = {
          repo = "git@github.com:amatos/espanso-expansions.git";
          dir = "${config.home.homeDirectory}/Developer/espanso-expansions";
        };

        # alberth's public Espanso matches, built from meta (match/alberth.yml).
        # Only used on hosts that include the espanso aspect.
        services.espanso.matches.alberth.matches = [
          {
            trigger = ";;pgpkey";
            replace = meta.gpgKey;
          }
        ];

        # Licensed theme pack (see modules/den/dracula-pro.nix). Access comes from
        # alberth's GitHub account, so the URL alone gives nobody else anything.
        # Only cloned on hosts with an app that uses it (Ghostty), so headless hosts
        # never try.
        magnanix.draculaPro = {
          enable = true;
          repo = "git@github.com:dracula-pro/dracula-pro.git";
        };

        # A real file rather than home.file: that would be a symlink into /nix/store,
        # which sshd's StrictModes rejects because the store is group-writable.
        home.activation.authorizedKeys =
          let
            authorizedKeys = pkgs.writeText "authorized_keys" (lib.concatLines meta.authorizedKeys);
          in
          lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            run mkdir -p "$HOME/.ssh"
            run chmod 700 "$HOME/.ssh"
            run install -m 600 ${authorizedKeys} "$HOME/.ssh/authorized_keys"
          '';
      };

    user = {
      createHome = true;
      description = meta.fullName;
    };

    # Login shell: Nix's zsh (not macOS's /bin/zsh). The zsh aspect enables
    # programs.zsh at system level, which this setting requires.
    os =
      { pkgs, ... }:
      {
        users.users.${meta.username} = {
          # On NixOS this also overrides the fish default set by the shell.fish aspect.
          shell = pkgs.zsh;

          # Keys that may log in as alberth over SSH, on hosts that include the
          # openssh aspect. nix-darwin puts them in /etc/ssh/nix_authorized_keys.d.
          openssh.authorizedKeys.keys = meta.authorizedKeys;
        };
      };

    # nix-darwin only applies users.users.<name>.shell to users in users.knownUsers,
    # and adding alberth there would make nix-darwin manage (and delete) the account.
    # So set the shell on the existing account after every activation instead, and
    # list it in /etc/shells (nix-darwin doesn't add programs.zsh to it), which
    # chsh and login require.
    darwin =
      { pkgs, ... }:
      {
        environment.shells = [ pkgs.zsh ];

        system.activationScripts.postActivation.text = ''
          if [ "$(dscl . -read /Users/${meta.username} UserShell)" != "UserShell: /run/current-system/sw/bin/zsh" ]; then
            echo "setting ${meta.username}'s login shell to Nix zsh..." >&2
            dscl . -create /Users/${meta.username} UserShell /run/current-system/sw/bin/zsh
          fi
        '';
      };

    # extraGroups and hashedPasswordFile are NixOS-only users.users options
    # (not supported by nix-darwin's users.users submodule).
    nixos =
      { config, ... }:
      {
        # Login password, the same on every NixOS host: a yescrypt hash
        # (`mkpasswd -m yescrypt`) under `alberth_password` in common/alberth_password.yaml.
        # neededForUsers decrypts it before the user accounts are created. base sets
        # users.mutableUsers = false, so this password wins over `passwd` changes.
        #
        # Never manage this password on macOS: nix-darwin has no password option, and
        # changing it with `dscl` breaks the login keychain and the FileVault token.
        sops.secrets.alberth_password = {
          sopsFile = "${inputs.secrets}/common/alberth_password.yaml";
          neededForUsers = true;
        };

        users.users.${meta.username} = {
          extraGroups = [
            "dialout" # Or else: Permission denied: ‘/dev/ttyUSB0’
            "input"
            "pcsc" # YubiKey from outside the desktop session (cli.yubikey)
            "tty"
          ];

          hashedPasswordFile = config.sops.secrets.alberth_password.path;
        };
      };
  };
}
