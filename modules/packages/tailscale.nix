# Aspect:    den.aspects.tailscale
# Platforms: nixos, darwin
# Purpose:   Tailscale: tailscaled on NixOS, the App Store app on macOS (through
#            `mas`, so you must be signed in to the App Store).
#
# Notes:
# - Log in once after the first switch: `sudo tailscale up` on NixOS, the menu
#   bar app on macOS.
# - The App Store app doesn't put a CLI on PATH, but its binary acts as one when
#   run from a terminal, so a `tailscale` wrapper execs it.
# - Hosts with this aspect reach the home servers' mail relays, Attic caches
#   and NTP servers by their Tailscale names (muninn.ts, huginn.ts) instead of
#   the LAN ones, so they keep working away from home. NTP's is only a
#   default: a host that needs addresses (tenabrae) overrides it.
{ lib, ... }:
let
  servers = import ../den/_home-servers.nix;
  tailscaleHosts = map (s: s.tailscaleHost) servers;
in
{
  den.aspects.tailscale = {
    os.local = {
      mail.relayHosts = tailscaleHosts;
      attic.via = "tailscale";
      ntp.serverHosts = lib.mkDefault tailscaleHosts;
    };

    nixos.services.tailscale.enable = true;

    darwin =
      { pkgs, ... }:
      {
        homebrew.masApps.Tailscale = 1475387142;

        environment.systemPackages = [
          (pkgs.writeShellScriptBin "tailscale" ''
            exec /Applications/Tailscale.app/Contents/MacOS/Tailscale "$@"
          '')
        ];
      };
  };
}
