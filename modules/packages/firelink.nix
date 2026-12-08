# Aspect:    den.aspects.macos.firelink
# Platforms: home-manager (darwin)
# Purpose:   Firelink, a download manager for segmented and multi-mirror
#            downloads, BitTorrent and media playlists. Not in nixpkgs or
#            homebrew-cask, so it's packaged locally in pkgs/firelink.nix
#            (update steps are at the top of that file).
#
# Notes:
# - Home Manager copies the app from the Nix store on every switch, so
#   anything its in-app updater installs is replaced at the next switch.
#   Update it by bumping pkgs/firelink.nix instead.
# - Upstream signs the app ad hoc and doesn't notarize it. Nix-fetched files
#   aren't quarantined, so Gatekeeper doesn't block it at launch.
{
  den.aspects.macos.firelink = {
    homeManager = { pkgs, ... }: {
      home.packages = [
        (pkgs.callPackage ../../pkgs/firelink.nix { })
      ];
    };
  };
}
