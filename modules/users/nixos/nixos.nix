# User:      nixos (den.aspects.nixos)
# Platforms: nixos, home-manager
# Purpose:   Local admin account on mjolnir, alongside alberth.
#
# Notes:
# - Admin: the `sudo` aspect (via base) puts every user in wheel, with
#   passwordless sudo.
# - SSH: alberth's keys (den.aspects.alberth.meta.authorizedKeys).
# - Password: the nix-secrets secret `common/nixos_password`, a yescrypt hash
#   (`mkpasswd -m yescrypt`). Until that file is in amatos/secrets every build
#   warns and the account has SSH keys only. base sets users.mutableUsers =
#   false, so this password always wins over `passwd`.
# - Login shell is Nix's zsh, like alberth's.
{ den, inputs, ... }:
let
  username = "nixos";
  passwordSecret = "common/nixos_password";
  hasPassword = builtins.pathExists "${inputs.secrets}/${passwordSecret}.enc";
in
{
  den.aspects.nixos = {
    includes = [ den.batteries.define-user ];

    homeManager = {
      # Set to the release nixos's Home Manager was first set up with
      home.stateVersion = "26.05";
    };

    user = {
      createHome = true;
      description = "NixOS admin";
    };

    nixos =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      lib.mkMerge [
        {
          users.users.${username} = {
            shell = pkgs.zsh;
            openssh.authorizedKeys.keys = den.aspects.alberth.meta.authorizedKeys;
          };

          warnings =
            lib.optional (!hasPassword)
              "nixos user: no `${passwordSecret}` in amatos/secrets, so the account has no password (SSH keys only). See modules/users/nixos/nixos.nix.";
        }

        (lib.mkIf hasPassword {
          security.nix-secrets.secrets.${passwordSecret} = {
            enable = true;
            neededForUsers = true;
          };
          users.users.${username}.hashedPasswordFile =
            config.security.nix-secrets.secrets.${passwordSecret}.path;
        })
      ];
  };
}
