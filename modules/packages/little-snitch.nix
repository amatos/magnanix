# Aspect:    den.aspects.macos.littleSnitch
# Platforms: darwin
# Purpose:   Little Snitch by Objective Development, a host-based application
#            firewall that asks before apps connect out, as a Homebrew cask
#            (not packaged in nixpkgs). The cask updates itself (auto_updates).
#
# Notes:
# - Only the app is managed here. Its network extension has to be allowed in
#   System Settings on first launch, rules live in Little Snitch itself, and
#   the licence is entered in the app.
{
  den.aspects.macos.littleSnitch = {
    darwin = {
      homebrew.casks = [ "little-snitch" ];
    };
  };
}
