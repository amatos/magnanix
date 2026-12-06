# Aspect:    den.aspects.macos.lingonPro
# Platforms: darwin
# Purpose:   Lingon Pro by Peter Borg, a GUI for creating and editing launchd
#            jobs (start apps, run scripts or commands on a schedule or event),
#            as a Homebrew cask (not packaged in nixpkgs). The cask updates
#            itself (auto_updates).
#
# Notes:
# - Only the app is managed here. Jobs made with it are plain launchd plists
#   that Lingon writes itself, outside this repo; the licence is entered in the
#   app.
{
  den.aspects.macos.lingonPro = {
    darwin = {
      homebrew.casks = [ "lingon-pro" ];
    };
  };
}
