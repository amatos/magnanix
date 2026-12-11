# Aspect:    den.aspects.macos.kaleidoscope
# Platforms: darwin, home-manager
# Purpose:   Kaleidoscope, which compares and merges text, image and folder
#            differences, as a Homebrew cask. Also makes its `ksdiff` CLI
#            Jujutsu's diff and merge tool.
#
# Notes:
# - The cask links ksdiff into /opt/homebrew/bin, which isn't on PATH, so jj
#   calls it by full path.
# - The jj settings only take effect for users with programs.jujutsu enabled
#   (den.aspects.jujutsu); for everyone else they write nothing.
# - `jj diff` opens Kaleidoscope instead of printing to the terminal; use
#   `jj diff --git` (or `--tool :color-words`) for inline output.
let
  ksdiff = "/opt/homebrew/bin/ksdiff";
in
{
  den.aspects.macos.kaleidoscope = {
    darwin = {
      homebrew.casks = [ "kaleidoscope" ];
    };

    homeManager.programs.jujutsu.settings = {
      ui = {
        diff-formatter = "ksdiff";
        merge-editor = "ksdiff";
      };
      merge-tools.ksdiff = {
        program = ksdiff;
        # One ksdiff call per changed file, rather than one for whole directories.
        diff-invocation-mode = "file-by-file";
        diff-args = [
          "--partial-changeset"
          "$left"
          "$right"
        ];
        merge-args = [
          "--merge"
          "--output"
          "$output"
          "--base"
          "$base"
          "$left"
          "$right"
        ];
      };
    };
  };
}
