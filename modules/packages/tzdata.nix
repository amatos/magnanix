# Aspect:    den.aspects.tzdata (included by base)
# Platforms: nixos
# Purpose:   Sets the system time zone to `timeZone` from
#            modules/den/_variables.nix. (macOS sets its time zone itself, in
#            System Settings.)
let
  inherit (import ../den/_variables.nix) timeZone;
in
{
  den.aspects.tzdata = {
    nixos = {
      time.timeZone = timeZone;
    };
  };
}
