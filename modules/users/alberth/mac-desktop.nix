# User:      alberth (den.aspects.alberth.macDesktop)
# Platforms: darwin (and home-manager through mas)
# Purpose:   alberth's Mac desktop: their Dock and the macOS apps they want on
#            every Mac they use as primary user.
#
# Notes:
# - Opt-in per host: included from den.aspects.<host>.provides.alberth next to
#   den.batteries.primary-user. The Dock is applied to the host's primary user
#   (system.primaryUser), so only include this where that is alberth.
# - Everything here is macOS-only except LibreOffice and Obsidian (also in
#   alberth.linuxDesktop); use alberth.linuxDesktop on NixOS hosts instead.
{ den, ... }:
{
  den.aspects.alberth.macDesktop = {
    includes = [
      den.aspects.alberth.commonDesktop
      den.aspects.alberth.macos.dock
      den.aspects.macos.appInspection
      den.aspects.macos.blackInk
      den.aspects.macos.defaultFolderX
      den.aspects.macos.deltaSnap
      den.aspects.macos.dropDown
      den.aspects.macos.hammerspoon2
      den.aspects.macos.hazel
      den.aspects.macos.lingonPro
      den.aspects.macos.littleSnitch
      den.aspects.macos.macMouseFix
      den.aspects.macos.marsEdit
      den.aspects.macos.mas
      den.aspects.macos.omniwm
      den.aspects.macos.raycast
      den.aspects.macos.setapp
      den.aspects.macos.skim
      den.aspects.macos.spamsieve
      den.aspects.macos.supaSideBar
      den.aspects.libreoffice
      den.aspects.obsidian
    ];
  };
}
