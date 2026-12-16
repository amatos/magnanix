# Aspect:    den.aspects.gaming
# Platforms: darwin, nixos
# Purpose:   The gaming bundle: Steam on both platforms; GameMode, Lutris,
#            MangoHud, Wine (WoW64) and WowUp on NixOS.
#
# Notes:
# - On macOS only Steam does anything; the other aspects are NixOS-only.
{ den, ... }:
{
  den.aspects.gaming = {
    includes = [
      den.aspects.gaming.gamemode
      den.aspects.gaming.lutris
      den.aspects.gaming.mangohud
      den.aspects.gaming.steam
      den.aspects.gaming.winewow64
      den.aspects.gaming.wowup
    ];
  };
}
