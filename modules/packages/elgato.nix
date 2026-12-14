# Aspect:    den.aspects.elgato
# Platforms: darwin, nixos
# Purpose:   Elgato device software: Elgato's own apps as casks on macOS, and
#            open-source stand-ins on NixOS (Elgato doesn't support Linux).
#
# Notes:
# - NixOS: the Stream Deck is handled by den.aspects.opendeck, not here. Use
#   keylight-cli / Keylight Controller for Key Lights.
# - Nothing on NixOS replaces the capture device utility, Studio or Wave Link.
{
  den.aspects.elgato = {
    # Elgato's own apps are macOS/Windows only and not in nixpkgs.
    darwin.homebrew.casks = [
      "elgato-capture-device-utility"
      "elgato-control-center"
      "elgato-stream-deck"
      "elgato-studio"
      "elgato-wave-link"
    ];

    # Open-source stand-ins on NixOS. There is nothing for the capture devices,
    # Elgato Studio or Wave Link. The Stream Deck uses den.aspects.opendeck.
    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = with pkgs; [
          # Key Lights
          keylight-cli
          keylight-controller-mschneider82
        ];
      };
  };
}
