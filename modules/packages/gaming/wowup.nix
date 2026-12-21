# Aspect:    den.aspects.gaming.wowup (part of den.aspects.gaming.worldOfWarcraft)
# Platforms: darwin, nixos
# Purpose:   WowUp, a World of Warcraft addon manager: the CurseForge edition
#            from nixpkgs on NixOS (unfree), the Homebrew cask on macOS.
#
# Notes:
# - wowup-cf is the only edition in nixpkgs; it gets addons from CurseForge as
#   well as WowUp's other sources. It's a native Linux app, so no Wine.
# - nixpkgs builds wowup-cf for x86_64-linux only, so macOS uses the `wowup`
#   cask (the standard edition, without CurseForge addons; the curseForge
#   aspect covers those on macOS).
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

    darwin = {
      homebrew.casks = [ "wowup" ];
    };
  };
}
