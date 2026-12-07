# Aspect:    den.aspects.gaming.winewow64 (part of den.aspects.gaming)
# Platforms: nixos
# Purpose:   Wine in WoW64 mode, for running Windows programs outside Steam.
#
# Notes:
# - WoW64 runs 32-bit Windows programs through the 64-bit Wine, without the
#   32-bit Linux libraries.
# - stableFull is the stable release with the optional features (Wayland,
#   GStreamer, CUPS and the like) built in.
{
  den.aspects.gaming.winewow64 = {
    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.wineWow64Packages.stableFull ];
      };
  };
}
