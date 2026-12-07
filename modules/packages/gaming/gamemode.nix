# Aspect:    den.aspects.gaming.gamemode (part of den.aspects.gaming)
# Platforms: nixos
# Purpose:   GameMode, which lets games ask for a performance CPU governor and
#            higher priority while they run.
#
# Notes:
# - Games don't use it on their own: add `gamemoderun %command%` to a game's
#   launch options in Steam.
# - GameMode only renices games for members of the gamemode group, so the user
#   is added to it.
{
  den.aspects.gaming.gamemode = {
    includes = [
      (
        { user, ... }:
        {
          nixos.users.users.${user.userName}.extraGroups = [ "gamemode" ];
        }
      )
    ];

    nixos = {
      programs.gamemode.enable = true;
    };
  };
}
