# Aspect:    den.aspects.macos.dropDown
# Platforms: darwin (Apple silicon)
# Purpose:   Drop Down (unfree), a menu bar organizer that keeps chosen icons in
#            a panel under one chevron. Not in nixpkgs or homebrew-cask, so it's
#            packaged locally in pkgs/drop-down.nix (update steps are at the top
#            of that file).
#
# Notes:
# - Installed with environment.systemPackages, not home.packages: on macOS 27
#   it only hides icons when run from /Applications or a folder inside it.
#   nix-darwin puts it in /Applications/Nix Apps; Home Manager would use
#   ~/Applications, which doesn't count.
# - nix-darwin copies the app from the Nix store on every switch, so update it
#   by bumping pkgs/drop-down.nix, not with its in-app updater.
{ den, ... }:
{
  den.aspects.macos.dropDown = {
    includes = [
      (den.batteries.unfree [
        "drop-down"
      ])
    ];

    darwin =
      { pkgs, ... }:
      {
        environment.systemPackages = [
          (pkgs.callPackage ../../pkgs/drop-down.nix { })
        ];
      };
  };
}
