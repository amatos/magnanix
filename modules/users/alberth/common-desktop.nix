# User:      alberth (den.aspects.alberth.commonDesktop)
# Platforms: home-manager
# Purpose:   What alberth wants on every desktop, macOS or NixOS: SSH with the
#            desktop's YubiKey.
#
# Notes:
# - Included by alberth.macDesktop and alberth.linuxDesktop, not by hosts.
{ den, ... }:
{
  den.aspects.alberth.commonDesktop.includes = [ den.aspects.alberth.sshYubikey ];
}
