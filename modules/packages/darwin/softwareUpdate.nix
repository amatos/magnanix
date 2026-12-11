# Aspect:    den.aspects.darwin.softwareUpdate (part of darwin.customizations)
# Platforms: darwin
# Purpose:   Keeps macOS and App Store apps up to date without asking: checks
#            for updates, downloads them in the background and installs both
#            macOS updates and App Store app updates.
#
# Notes:
# - The App Store keys are adapted from jpe-nix/nix-darwin
#   (modules/darwin/app-updates.nix).
# - nix-darwin only has an option for AutomaticallyInstallMacOSUpdates; the
#   rest go through CustomSystemPreferences. Those domains are keyed by their
#   absolute path: activation runs `defaults write` as root, so a bare domain
#   (com.apple.SoftwareUpdate) would land in /var/root/Library/Preferences and
#   change nothing system-wide.
# - App Store apps include those installed by `mas`. Homebrew casks are not
#   covered: they update through brew or their own updaters.
{
  den.aspects.darwin.softwareUpdate = {
    darwin.system.defaults = {
      SoftwareUpdate = {
        AutomaticallyInstallMacOSUpdates = true;
      };

      CustomSystemPreferences = {
        "/Library/Preferences/com.apple.SoftwareUpdate" = {
          AutomaticCheckEnabled = true;
          AutomaticDownload = true;
          AutomaticallyInstallAppUpdates = true;
        };
        "/Library/Preferences/com.apple.commerce".AutoUpdate = true;
      };
    };
  };
}
