# Aspect:    den.aspects.github
# Platforms: home-manager
# Purpose:   The GitHub CLI (`gh`). Log in once with `gh auth login`.
#
# Notes (changes from gh's defaults):
# - git_protocol = ssh: `gh repo clone` and `gh pr checkout` use SSH remotes
#   (through the 1Password agent where it runs) instead of https.
# - Pager: delta, the same as git's (den.aspects.git), so `gh pr diff` looks
#   like `git diff`.
# - Alias `gh co` = `gh pr checkout`.
# - The editor is left unset, so gh uses $VISUAL (Zed with --wait) or $EDITOR.
_: {
  den.aspects.github.homeManager =
    { config, lib, ... }:
    {
      programs.gh = {
        enable = true;
        settings = {
          git_protocol = "ssh";
          pager = lib.getExe config.programs.delta.package;
          aliases.co = "pr checkout";
        };
      };
    };
}
