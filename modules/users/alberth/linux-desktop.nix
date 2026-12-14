# User:      alberth (den.aspects.alberth.linuxDesktop)
# Platforms: nixos, home-manager (through the aspects it includes)
# Purpose:   alberth's Linux desktop: the GUI apps they want on every NixOS
#            desktop they use.
#
# Notes:
# - Opt-in per host: included from den.aspects.<host>.provides.alberth, the
#   Linux counterpart of alberth.macDesktop.
# - Apps only. The desktop environment (plasma, niri, hyprland), hardware
#   (amdgpu, audio, bluetooth, elgato) and fonts stay in the host's includes.
{ den, ... }:
{
  den.aspects.alberth.linuxDesktop = {
    includes = [
      den.aspects._1password
      den.aspects.browsers
      den.aspects.browsers.linux.helium
      den.aspects.espanso
      den.aspects.ghostty
      den.aspects.obsidian
      den.aspects.whatsapp
      den.aspects.zed
    ];
  };
}
