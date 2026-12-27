# Aspect:    den.aspects.base (added to every host via den.default.includes)
# Platforms: nixos, darwin, home-manager (through the aspects it includes)
# Purpose:   The baseline every host and user gets: hostname, shells, macOS
#            defaults and firewall, sudo, mail, the binary cache client, NTP,
#            git, Neovim and the everyday CLI/TUI tools, and Python (python3,
#            uv, Ruff). LANG is en_US.UTF-8 everywhere.
#
# Notes:
# - To give something to every machine, include it here. To give it to one
#   machine, include it from that host's aspect; to one person, from the user's.
# - NixOS hosts also get users.mutableUsers = false (see below), so passwords
#   only come from the flake.
{ den, ... }:
{
  den = {
    # Baseline configuration for every host.
    aspects.base = {
      # Sets the OS hostname from the Den host name, which must match
      # `scutil --get LocalHostName` (macOS) or `hostname` (NixOS).
      # The aspects below are shared by all hosts and their users.
      includes = [
        den.batteries.hostname

        den.aspects.attic.client
        den.aspects.cli.admin
        den.aspects.cli.bat
        den.aspects.cli.btop
        den.aspects.cli.dnstools
        den.aspects.cli.eza
        den.aspects.cli.fastfetch
        den.aspects.cli.fwupd
        den.aspects.cli.imagemagick
        den.aspects.cli.lspci
        den.aspects.cli.lsusb
        den.aspects.cli.tealdeer
        den.aspects.cli.trash
        den.aspects.cli.utils
        den.aspects.cli.yubikey
        den.aspects.cli.zoxide
        den.aspects.darwin.customizations
        den.aspects.ghostty.terminfo
        den.aspects.git
        den.aspects.macos.firewall
        den.aspects.mail
        den.aspects.nix-tools
        den.aspects.ntp.client
        den.aspects.nixosKernel # NixOS-only: defines just the `nixos` class
        den.aspects.python
        den.aspects.rex-server
        den.aspects.shell.bash
        den.aspects.shell.fish
        den.aspects.shell.nushell
        den.aspects.shell.zsh
        den.aspects.sudo
        den.aspects.systemdBoot # NixOS-only: defines just the `nixos` class
        den.aspects.tui.atuin
        den.aspects.tui.neovim
        den.aspects.tui.yazi
        den.aspects.tui.zellij
        den.aspects.tzdata
      ];

      # Shared by all hosts (`os` lands in `darwin` on macOS and `nixos` on NixOS)
      os = { };

      # macOS-only baseline: den.aspects.base.darwin, applied only on nix-darwin hosts.
      # Put options here that nix-darwin has and NixOS lacks.
      darwin = {
        # macOS sets no LANG, so shells not started by a terminal app get the C
        # locale (no UTF-8). This goes into /etc/zshenv, /etc/bashrc and fish's config.
        environment.variables.LANG = "en_US.UTF-8";
      };

      # NixOS-only baseline: den.aspects.base.nixos, applied only on NixOS hosts.
      # Put options here that NixOS has and nix-darwin lacks.
      nixos = {
        # Accounts and passwords come only from the flake: each switch resets them, and
        # `passwd` can't change them. Every user on a NixOS host needs a password option
        # (hashedPassword or hashedPasswordFile) or SSH keys to log in; NixOS refuses to
        # build if no admin account can. nix-darwin has no such option.
        users.mutableUsers = false;

        # Sets LANG. The same as NixOS's default, made explicit to match macOS.
        i18n.defaultLocale = "en_US.UTF-8";
      };
    };

    default.includes = [ den.aspects.base ];

    # Every host accepts what its users' aspects write to `os`, `nixos` and
    # `darwin` (login shell, SSH authorized keys, ...). Since Den 0.20 (#694)
    # that content otherwise stays with the user once the transition default
    # ends on 2027-01-01.
    schema.host.includes = [ den.batteries.user-aspects ];
  };
}
