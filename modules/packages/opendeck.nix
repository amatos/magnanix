# Aspect:    den.aspects.opendeck
# Platforms: nixos
# Purpose:   OpenDeck, Stream Deck software for Linux that runs Elgato's own
#            Stream Deck plugins, from the community opendeck-nix flake.
#
# Notes:
# - OpenDeck isn't in nixpkgs (NixOS/nixpkgs#358223 waits on a Deno build
#   helper) and upstream ships no flake, so it comes from Kitt3120/opendeck-nix.
#   It has no binary cache: the host builds it.
# - The flake's nixpkgs is not made to follow ours: its README warns that
#   doing so causes hash mismatches in its fixed-output derivations.
# - The module installs OpenDeck and its udev rules (Stream Deck access for the
#   logged-in user).
# - OpenDeck replaces Boatswain and streamdeck-ui, which den.aspects.elgato
#   no longer installs. Only one app can hold a Stream Deck at a time.
# - Plugins that run their own binaries may not work on NixOS
#   (Kitt3120/opendeck-nix#6).
# - Update with `nix flake update opendeck`.
{ inputs, ... }:
{
  flake-file.inputs.opendeck = {
    url = "github:Kitt3120/opendeck-nix";
    inputs.nixpkgs.autoFollow = false;
  };

  den.aspects.opendeck.nixos = {
    imports = [ inputs.opendeck.nixosModules.default ];
    programs.opendeck.enable = true;
  };
}
