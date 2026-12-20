# Aspect:    den.aspects.libreoffice
# Platforms: darwin, nixos
# Purpose:   LibreOffice, the office suite: the `libreoffice` Homebrew cask on
#            macOS, and nixpkgs' `libreoffice` on NixOS.
#
# Notes:
# - nixpkgs' source-built `libreoffice` is Linux-only. Its darwin option,
#   `libreoffice-bin`, repackages the official app and trails upstream, so macOS
#   uses the cask instead.
# - The cask isn't `auto_updates`, so `brew upgrade` on each switch keeps it
#   current.
{
  den.aspects.libreoffice = {
    darwin = {
      homebrew.casks = [ "libreoffice" ];
    };

    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.libreoffice ];
      };
  };
}
