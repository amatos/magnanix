# Aspect:    none (flake inputs and a Den host option)
# Platforms: nixos
# Purpose:   Lets a NixOS host track the stable release instead of unstable.
#            Declares the stable nixpkgs and Home Manager inputs and adds
#            `channel` to every Den host:
#
#              den.hosts.x86_64-linux.muninn.channel = "stable";
#
#            A stable host is built with nixpkgs-stable's nixosSystem and gets
#            home-manager-stable's NixOS module; everything else stays on
#            `nixpkgs` and `home-manager` (unstable).
#
# Notes:
# - Branches are set in ./_versions.nix. nixpkgs-stable and home-manager-stable
#   must be on the same release; move them together every six months.
# - Desktops (magnus, fortuna) and the default test VMs stay on unstable;
#   servers (mjolnir, muninn, tenabrae) and nixostron-stable-* are stable.
#   minixos isn't a Den host; it uses nixpkgs-stable directly (minixos.nix).
# - Aspects shared by both channels must evaluate on both: an option that only
#   exists on unstable breaks the stable hosts. CI evaluates every host, and
#   `nixostron-vm test <ref> --stable` boots one.
# - Only nixos hosts: magnus is the only darwin host and stays on unstable, so
#   there is no stable nix-darwin input. Setting "stable" on a darwin host fails.
# - Other inputs (sops-nix, disko, nix-secrets, rex, lazyvim-nix, determinate)
#   still follow the unstable `nixpkgs`. Their modules use the host's packages;
#   anything they build themselves comes from unstable.
{ inputs, lib, ... }:
let
  versions = import ./_versions.nix;
in
{
  flake-file.inputs = {
    # Nixpkgs for stable hosts, straight from a channel branch like `nixpkgs`
    nixpkgs-stable.url = "github:NixOS/nixpkgs/${versions.nixpkgs-stable}";

    # Home Manager for stable hosts; must match nixpkgs-stable's release
    home-manager-stable = {
      url = "github:nix-community/home-manager/${versions.home-manager-stable}";
      inputs.nixpkgs.follows = "nixpkgs-stable";
    };
  };

  den.schema.host.imports = [
    (
      { config, ... }:
      {
        options.channel = lib.mkOption {
          type = lib.types.enum [
            "unstable"
            "stable"
          ];
          default = "unstable";
          description = ''
            Which nixpkgs and Home Manager release this host tracks: `unstable`
            (the `nixpkgs` and `home-manager` inputs) or `stable` (the
            `nixpkgs-stable` and `home-manager-stable` inputs). NixOS only.
          '';
        };

        config = lib.mkIf (config.channel == "stable") {
          instantiate =
            if config.class == "nixos" then
              inputs.nixpkgs-stable.lib.nixosSystem
            else
              throw "channel = \"stable\" is only supported on NixOS hosts (see modules/den/channels.nix)";
          home-manager.module = inputs.home-manager-stable.nixosModules.home-manager;
        };
      }
    )
  ];
}
