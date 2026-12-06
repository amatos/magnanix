# Aspect:    den.aspects.macos.transmission
# Platforms: darwin
# Purpose:   Transmission, the open-source BitTorrent client, as a Homebrew
#            cask. The cask updates itself (auto_updates).
{
  den.aspects.macos.transmission = {
    darwin = {
      homebrew.casks = [ "transmission" ];
    };
  };
}
