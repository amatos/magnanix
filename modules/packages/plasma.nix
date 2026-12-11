# Aspect:    den.aspects.plasma
# Platforms: nixos
# Purpose:   KDE Plasma 6 on Wayland, started from Plasma Login Manager (KDE's
#            successor to SDDM). Trimmed for a desktop that mostly plays games
#            from Steam.
#
# Notes:
# - The Plasma module brings the core desktop (KWin, Plasma shell, System
#   Settings, Breeze, KWallet unlocked at login through PAM, the KDE portal,
#   polkit agent and power-profiles-daemon), plus widgets for what the host
#   enables: plasma-nm with NetworkManager, bluedevil with BlueZ, plasma-pa
#   with PipeWire.
# - On top of that it installs a set of optional apps. The ones not wanted
#   here are in environment.plasma6.excludePackages below; delete a line to
#   get that app back. The full list is optionalPackages in nixpkgs'
#   nixos/modules/services/desktop-managers/plasma6.nix.
# - Kept: Dolphin (files), Konsole (Dolphin's terminal panel uses it),
#   Spectacle (screenshots and recordings), Gwenview (images), Okular (PDFs),
#   Ark (archives), ffmpegthumbs (video thumbnails), the browser
#   integration, KRDP (RDP server, for a full desktop from another machine;
#   off until it's turned on in System Settings) and Union (Plasma's newer
#   theme engine).
# - Plasma and a Hyprland shell aspect can't share a host: both set up the
#   portals and a display manager.
{
  den.aspects.plasma = {
    nixos =
      { pkgs, ... }:
      {
        environment.plasma6.excludePackages = with pkgs.kdePackages; [
          elisa # music player
          kate # text editor (Zed is the editor here)
          ktexteditor # Kate's elevated-save helper
          khelpcenter # KDE handbook viewer
          plasma-keyboard # on-screen keyboard, for touch screens
        ];

        services = {
          desktopManager.plasma6.enable = true;

          displayManager.plasma-login-manager.enable = true;

          # Orca, the screen reader the Plasma module turns on by default.
          orca.enable = false;
        };
      };
  };
}
