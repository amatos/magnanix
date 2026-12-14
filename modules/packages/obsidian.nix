# Aspect:    den.aspects.obsidian
# Platforms: home-manager (darwin, nixos)
# Purpose:   Obsidian, the Markdown notes app, from nixpkgs (unfree) through
#            Home Manager's programs.obsidian on both macOS and Linux.
#
# Notes:
# - Home Manager writes `updateDisabled = true` into obsidian.json, so the app
#   doesn't update itself; updates come with nixpkgs.
# - No vaults or settings are managed yet. programs.obsidian.vaults (and
#   defaultSettings) can manage app.json, appearance, core and community
#   plugins, themes, CSS snippets and hotkeys per vault.
# - The Obsidian Web Clipper for Safari is in den.aspects.macos.safariExtensions.
{ den, ... }:
{
  den.aspects.obsidian = {
    includes = [ (den.batteries.unfree [ "obsidian" ]) ];

    homeManager.programs.obsidian.enable = true;
  };
}
