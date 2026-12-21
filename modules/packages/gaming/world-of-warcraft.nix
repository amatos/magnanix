# Aspect:    den.aspects.gaming.worldOfWarcraft
# Platforms: darwin, nixos
# Purpose:   What World of Warcraft needs: Lutris and Wine (WoW64) on NixOS;
#            Battle.net and CurseForge on macOS; WowUp on both. On NixOS it
#            also opens the firewall to the LAN for TCP 47811 and mDNS.
#
# Notes:
# - The platform split comes from the included aspects themselves: each only
#   sets the class (nixos or darwin) it applies to.
# - The firewall rules are NixOS-only. The macOS application firewall filters
#   by app, not by port, and already lets signed apps (mDNSResponder,
#   Battle.net) accept connections (macos.firewall).
# - extraCommands needs the iptables backend; NixOS refuses it with nftables.
let
  inherit (import ../../den/_variables.nix) lanSubnet;
in
{ den, ... }:
{
  den.aspects.gaming.worldOfWarcraft = {
    includes = [
      # nixos
      den.aspects.gaming.lutris
      den.aspects.gaming.winewow64
      # darwin
      den.aspects.macos.battleNet
      den.aspects.gaming.curseForge
      # both
      den.aspects.gaming.wowup
    ];

    nixos = {
      # Appended to nixos-fw before its final refuse rule. mDNS over IPv6
      # comes from link-local addresses, which are the LAN by definition.
      networking.firewall.extraCommands = ''
        iptables -A nixos-fw -p tcp -s ${lanSubnet} --dport 47811 -j nixos-fw-accept
        iptables -A nixos-fw -p udp -s ${lanSubnet} --dport 5353 -j nixos-fw-accept
        ip6tables -A nixos-fw -p udp -s fe80::/10 --dport 5353 -j nixos-fw-accept
      '';
    };
  };
}
