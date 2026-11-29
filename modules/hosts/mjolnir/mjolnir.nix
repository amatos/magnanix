# Host:      mjolnir (den.aspects.mjolnir)
# Platform:  x86_64-linux (NixOS), physical machine
# Purpose:   Headless server running authentik (identity provider) behind
#            nginx at auth.home.matos.cc, with Tailscale and SSH (keys only).
#            See documentation/mjolnir.md.
#
# Notes:
# - Disk: GPT, 1 GiB ESP, ext4 root via disko (_disk-config.nix). Set the
#   drive's by-id path there before installing.
# - Users: alberth (primary) and nixos (admin; see modules/users/nixos).
# - Secrets: the host key is `host_mjolnir` in the secrets registry; authentik
#   needs `hosts/mjolnir/authentik_env` (see modules/packages/authentik.nix).
# - Requests certificates for mjolnir.home.matos.cc, mjolnir.ts.matos.cc and
#   auth.home.matos.cc. auth.home.matos.cc needs a LAN DNS record pointing here.
#
# Installing by hand (from the NixOS installer, booted in UEFI mode; for
# nixos-anywhere, see documentation/mjolnir.md):
#   1. set the drive id in _disk-config.nix
#   2. sudo nix run github:nix-community/disko -- --mode destroy,format,mount ./modules/hosts/mjolnir/_disk-config.nix
#   3. nixos-generate-config --no-filesystems --root /mnt, and replace
#      _hardware-configuration.nix with /mnt/etc/nixos/hardware-configuration.nix
#   4. copy the pre-generated SSH host key (`host_mjolnir` in the secrets
#      registry) to /mnt/etc/ssh/, so nix-secrets can decrypt the passwords
#   5. sudo nixos-install --no-root-passwd --flake .#mjolnir
{ den, ... }:
let
  hostName = "mjolnir";
  certbotOwners = "alberth@matos.cc";
  authentikHost = "auth.home.matos.cc";
in
{
  # Den sets nixpkgs.hostPlatform from this key; it matches the x86_64-linux in
  # _hardware-configuration.nix.
  den.hosts.x86_64-linux.mjolnir = {
    users.alberth = { };
    users.nixos = { };
    inherit hostName;
  };

  den.aspects.mjolnir = {
    includes = [
      den.aspects.authentik
      den.aspects.certbot
      den.aspects.disko
      den.aspects.nix-access-tokens
      den.aspects.tailscale

      # Headless server: SSH (keys only) is the way in. It also creates
      # /etc/ssh/ssh_host_ed25519_key, the key nix-secrets decrypts system secrets with.
      den.aspects.openssh
    ];

    nixos = {
      # The leading `_` keeps import-tree from loading these as flake modules.
      imports = [
        ./_disk-config.nix
      ];

      hardware.facter.reportPath = ./facter.json;
      system.stateVersion = "26.05";

      local.authentik.host = authentikHost;

      local.certbot = {
        email = "${certbotOwners}";
        fqdns = [
          "${hostName}.home.matos.cc"
          "${hostName}.ts.matos.cc"
          authentikHost
        ];
      };
    };
  };

  # alberth is the primary user on mjolnir (system.primaryUser on macOS, wheel on NixOS).
  den.aspects.mjolnir.provides.alberth.includes = [ den.batteries.primary-user ];
}
