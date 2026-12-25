# Aspect:    den.aspects.macos.hammerspoon2
# Platforms: darwin
# Purpose:   Hammerspoon 2, macOS desktop automation scripted in JavaScript, as
#            a Homebrew cask. Not in nixpkgs or homebrew-cask; it comes from the
#            developers' own tap (hammerspoon/tap). The cask updates itself
#            (auto_updates).
#
# Notes:
# - The tap is declared here because homebrew.onActivation.cleanup = "zap"
#   also untaps anything not declared in the flake.
# - Needs macOS 27 or later.
# - Only the app and its `hs2` command are managed here. The configuration stays
#   in ~/.config/Hammerspoon2.
{
  den.aspects.macos.hammerspoon2 = {
    darwin = {
      homebrew.taps = [ "hammerspoon/tap" ];
      homebrew.casks = [ "hammerspoon/tap/hammerspoon2" ];
    };
  };
}
