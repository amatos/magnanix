# Aspect:    den.aspects.macos.blackInk
# Platforms: darwin
# Purpose:   Black Ink by Red Sweater, for downloading, solving and printing
#            crossword puzzles, as a Homebrew cask.
#
# Notes:
# - The `black-ink` cask is `auto_updates`, so Black Ink updates itself and
#   `brew upgrade` leaves it alone.
{
  den.aspects.macos.blackInk = {
    darwin = {
      homebrew.casks = [ "black-ink" ];
    };
  };
}
