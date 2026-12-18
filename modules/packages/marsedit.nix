# Aspect:    den.aspects.macos.marsEdit
# Platforms: darwin
# Purpose:   Red Sweater's MarsEdit, a desktop blog editor for WordPress and
#            other blogging services, as a Homebrew cask. Paid; needs a licence
#            after the trial.
#
# Notes:
# - The `marsedit` cask is `auto_updates`, so MarsEdit updates itself and
#   `brew upgrade` leaves it alone.
{
  den.aspects.macos.marsEdit = {
    darwin = {
      homebrew.casks = [ "marsedit" ];
    };
  };
}
