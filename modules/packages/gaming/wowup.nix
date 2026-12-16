# Aspect:    den.aspects.gaming.wowup (part of den.aspects.gaming)
# Platforms: nixos
# Purpose:   WowUp (CurseForge edition), a World of Warcraft addon manager.
#            Unfree.
#
# Notes:
# - wowup-cf is the only edition in nixpkgs; it gets addons from CurseForge as
#   well as WowUp's other sources. It's a native Linux app, so no Wine.
# - Point it at the World of Warcraft folder inside the game's Wine prefix
#   (see documentation/gaming.md#wowup).
{ den, ... }:
{
  den.aspects.gaming.wowup = {
    includes = [ (den.batteries.unfree [ "wowup-cf" ]) ];

    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.wowup-cf ];
      };
  };
}
