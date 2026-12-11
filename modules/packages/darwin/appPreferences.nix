# Aspect:    den.aspects.darwin.appPreferences (part of darwin.customizations)
# Platforms: darwin
# Purpose:   Preferences for built-in macOS apps that have no nix-darwin option,
#            set through CustomUserPreferences.
#
# Notes (changes from macOS defaults):
# - The print queue app quits when its jobs finish.
# - Calendar shows week numbers.
{
  den.aspects.darwin.appPreferences = {
    darwin.system.defaults.CustomUserPreferences = {
      # Default: false (the print queue app stays open)
      "com.apple.print.PrintingPrefs"."Quit When Finished" = true;

      # Default: false
      "com.apple.iCal"."Show Week Numbers" = true;
    };
  };
}
