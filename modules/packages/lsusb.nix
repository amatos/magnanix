# Aspect:    den.aspects.cli.lsusb (included by base)
# Platforms: nixos, darwin
# Purpose:   usbutils (`lsusb`), for listing connected USB devices and their
#            descriptors on every host.
#
# Notes:
# - nixpkgs' usbutils only builds for Linux, so macOS gets the Homebrew
#   `usbutils` formula, the same tool ported to macOS.
{
  den.aspects.cli.lsusb = {
    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.usbutils ];
      };

    darwin.homebrew.brews = [ "usbutils" ];
  };
}
