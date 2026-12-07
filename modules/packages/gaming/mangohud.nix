# Aspect:    den.aspects.gaming.mangohud (part of den.aspects.gaming)
# Platforms: nixos
# Purpose:   MangoHud, an overlay showing FPS, frame times and CPU/GPU load in
#            Vulkan and OpenGL games.
#
# Notes:
# - NixOS has no programs.mangohud option, so it's just the package. Turn it
#   on per game with `mangohud %command%` in Steam's launch options.
{
  den.aspects.gaming.mangohud = {
    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.mangohud ];
      };
  };
}
