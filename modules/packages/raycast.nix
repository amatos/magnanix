# Aspect:    den.aspects.macos.raycast
# Platforms: darwin
# Purpose:   Raycast 2, the launcher and productivity app, as a Homebrew cask.
#            nixpkgs has it too, but Raycast updates itself, which it can't do
#            from the read-only Nix store. The cask is auto_updates, so
#            switches leave it alone.
#
# Notes:
# - The `raycast` cask tracks the current major version (Raycast 2), which is
#   Apple silicon only.
# - Only the app is managed here. Removing this aspect zaps the cask (homebrew
#   onActivation.cleanup = "zap"), which trashes Raycast's settings and local
#   data.
{
  den.aspects.macos.raycast = {
    darwin = {
      homebrew.casks = [ "raycast" ];
    };
  };
}
