# Aspect:    den.aspects.macos.arq
# Platforms: darwin
# Purpose:   Arq, the multi-cloud backup app, as a Homebrew cask. It isn't in
#            nixpkgs or the App Store; the license is bought from
#            arqbackup.com. The cask runs Arq's .pkg installer (may ask for an
#            admin password) and Arq updates itself. Backup plans and
#            destinations are set up in the app. See documentation/macos.md.
{
  den.aspects.macos.arq = {
    darwin = {
      homebrew.casks = [ "arq" ];
    };
  };
}
