# Aspect:    den.aspects.gaming.lutris (part of den.aspects.gaming)
# Platforms: nixos
# Purpose:   Lutris, a game manager whose install scripts set up a Wine prefix
#            per game, with DXVK and VKD3D-Proton, for games outside Steam
#            (e.g. Battle.net).
#
# Notes:
# - NixOS has no programs.lutris option, so it's just the package. It runs in
#   an FHS environment, so the Wine runners Lutris downloads work as they are.
{
  den.aspects.gaming.lutris = {
    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.lutris ];
      };
  };
}
