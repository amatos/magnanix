# Aspect:    den.aspects.macos.omniwm
# Platforms: darwin
# Purpose:   OmniWM, a tiling window manager with Niri-style scrolling columns
#            and Hyprland-style Dwindle layouts, and its `omniwmctl` command,
#            as a Homebrew cask. nixpkgs has it too, but trails its frequent
#            releases. The cask is auto_updates, so switches leave it alone and
#            updates are installed from the app.
#
# Notes:
# - Only the app is managed here. Its settings stay in ~/.config/omniwm, which
#   removing this aspect moves to the Trash (cleanup = "zap").
# - 0.9.7 and earlier can't install newer releases themselves; see
#   documentation/macos.md#omniwm.
{
  den.aspects.macos.omniwm = {
    darwin = {
      homebrew.casks = [ "omniwm" ];
    };
  };
}
