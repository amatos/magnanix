# Aspect:    den.aspects.gaming.steam (part of den.aspects.gaming)
# Platforms: darwin, nixos
# Purpose:   Steam: the Homebrew cask on macOS, programs.steam on NixOS (which
#            also sets up the 32-bit libraries and udev rules for controllers).
#            Unfree.
#
# Notes:
# - NixOS also gets a "Steam" session on the login screen: Big Picture inside
#   gamescope (SteamOS's compositor), for playing from the couch without the
#   desktop.
# - The firewall is open for Remote Play and local network game transfers.
# - Proton-GE is available as a compatibility tool; pick it per game under
#   Properties > Compatibility.
{ den, ... }:
{
  den.aspects.gaming.steam = {
    includes = [
      (den.batteries.unfree [
        "steam"
        "steam-unwrapped"
      ])
    ];

    darwin = {
      homebrew.casks = [ "steam" ];
    };

    nixos =
      { pkgs, ... }:
      {
        programs.steam = {
          enable = true;
          gamescopeSession.enable = true;
          remotePlay.openFirewall = true;
          localNetworkGameTransfers.openFirewall = true;
          extraCompatPackages = [ pkgs.proton-ge-bin ];
        };
      };
  };
}
