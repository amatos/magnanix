# Aspect:    den.aspects.macos.mos
# Platforms: darwin
# Purpose:   Mos, as a Homebrew cask: smooth scrolling for mice and separate
#            scroll directions for mouse and trackpad. Replaces Mac Mouse Fix
#            (den.aspects.macos.macMouseFix, kept but not included).
#            The cask updates itself (auto_updates).
#
# Notes:
# - It needs Accessibility permission (System Settings > Privacy & Security >
#   Accessibility) after the first launch.
# - Its settings live in the app, not here; see documentation/macos.md.
{
  den.aspects.macos.mos = {
    darwin = {
      homebrew.casks = [ "mos" ];
    };
  };
}
