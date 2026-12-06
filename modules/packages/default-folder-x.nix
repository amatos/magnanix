# Aspect:    den.aspects.macos.defaultFolderX
# Platforms: darwin
# Purpose:   Default Folder X by St. Clair Software, which adds recent and
#            favourite folders and quick navigation to Open and Save dialogs,
#            as a Homebrew cask (not packaged in nixpkgs). The cask updates
#            itself (auto_updates).
#
# Notes:
# - Only the app is managed here. It needs Accessibility access granted in
#   System Settings on first launch, and the licence is entered in the app.
{
  den.aspects.macos.defaultFolderX = {
    darwin = {
      homebrew.casks = [ "default-folder-x" ];
    };
  };
}
