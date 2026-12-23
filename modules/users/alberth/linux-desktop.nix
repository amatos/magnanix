# User:      alberth (den.aspects.alberth.linuxDesktop)
# Platforms: nixos, home-manager (through the aspects it includes)
# Purpose:   alberth's Linux desktop: the GUI apps they want on every NixOS
#            desktop they use.
#
# Notes:
# - Opt-in per host: included from den.aspects.<host>.provides.alberth, the
#   Linux counterpart of alberth.macDesktop.
# - gpg-agent (Home Manager's services.gpg-agent) runs here with a pinentry
#   wrapper: pinentry-egui when the gpg asking has a Wayland display, and
#   pinentry-curses otherwise (SSH). Headless hosts don't manage gpg-agent.
#   See documentation/yubikey.md.
# - Otherwise apps only. The desktop environment (plasma, niri, hyprland), hardware
#   (amdgpu, audio, bluetooth, elgato) and fonts stay in the host's includes.
{ den, ... }:
{
  den.aspects.alberth.linuxDesktop = {
    includes = [
      den.aspects.alberth.commonDesktop
      den.aspects._1password
      den.aspects.browsers
      den.aspects.browsers.linux.helium
      den.aspects.espanso
      den.aspects.ghostty
      den.aspects.libreoffice
      den.aspects.obsidian
      den.aspects.whatsapp
      den.aspects.zed
    ];

    homeManager =
      { pkgs, ... }:
      {
        # gpg-agent takes a single pinentry-program, and pinentry-egui has no
        # terminal fallback. gpg sends the agent its own WAYLAND_DISPLAY (unset
        # ones aren't sent), so this picks per request: egui for gpg run in the
        # desktop session, curses (on GPG_TTY) for gpg run over SSH.
        services.gpg-agent = {
          enable = true;
          pinentry.package = pkgs.writeShellApplication {
            name = "pinentry-auto";
            text = ''
              if [ -n "''${WAYLAND_DISPLAY:-}" ]; then
                exec ${pkgs.lib.getExe pkgs.pinentry-egui} "$@"
              fi
              exec ${pkgs.pinentry-curses}/bin/pinentry-curses "$@"
            '';
          };
        };
      };
  };
}
