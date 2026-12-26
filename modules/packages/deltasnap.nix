# Aspect:    den.aspects.macos.deltaSnap
# Platforms: darwin
# Purpose:   DeltaSnap, an APFS snapshot manager (app, Finder extension and
#            `dsnap` command), as a Homebrew cask. Not in nixpkgs or
#            homebrew-cask; it comes from the developers' own tap
#            (scaleninja/tap). The cask updates itself (auto_updates).
#
# Notes:
# - The tap is declared here because homebrew.onActivation.cleanup = "zap"
#   also untaps anything not declared in the flake.
# - Needs macOS 15 or later.
# - Only the app is managed here. Its background helper is approved in the app,
#   which then links `dsnap` and `deltasnap` into /usr/local/bin.
# - Before removing this aspect, run Assistant > Uninstall and Disable DeltaSnap
#   in the app; the cask doesn't unregister the helper or remove those links.
{
  den.aspects.macos.deltaSnap = {
    darwin = {
      homebrew.taps = [ "scaleninja/tap" ];
      homebrew.casks = [ "scaleninja/tap/deltasnap" ];
    };
  };
}
