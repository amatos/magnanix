# Aspect:    den.aspects.steam
# Platforms: darwin, nixos
# Purpose:   Steam: the Homebrew cask on macOS, programs.steam on NixOS (which
#            also sets up the 32-bit libraries and udev rules for controllers).
#            Unfree.
#
# Notes:
# - NixOS also gets a "Steam" session on the login screen: Big Picture inside
#   gamescope (SteamOS's compositor), for playing from the couch without the
#   desktop.
# - GameMode lets games ask for a performance CPU governor and higher
#   priority while they run. Steam doesn't use it on its own: add
#   `gamemoderun %command%` to a game's launch options.
{ den, ... }:
{
  den.aspects.steam = {
    includes = [
      (den.batteries.unfree [
        "steam"
        "steam-unwrapped"
      ])
      # GameMode only renices games for members of the gamemode group.
      (
        { user, ... }:
        {
          nixos.users.users.${user.userName}.extraGroups = [ "gamemode" ];
        }
      )
    ];

    darwin = {
      homebrew.casks = [ "steam" ];
    };

    nixos = {
      programs.steam = {
        enable = true;
        gamescopeSession.enable = true;
      };
      programs.gamemode.enable = true;
    };
  };
}
