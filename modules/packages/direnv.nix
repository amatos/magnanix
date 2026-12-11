# Aspect:    den.aspects.direnv
# Platforms: home-manager
# Purpose:   direnv, which loads a directory's .envrc (e.g. `use flake` for a dev
#            shell) on cd, with nix-direnv for cached, faster `use flake` and
#            shell hooks for bash, zsh, fish and Nushell.
#
# Notes:
# - hide_env_diff: direnv doesn't print the `export +AR +AS +CC ...` list of
#   every variable a dev shell changes. `direnv status` still shows what loaded.
_: {
  # direnv, with nix-direnv (a faster, caching `use flake`) and shell integration.
  den.aspects.direnv.homeManager.programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    config.global.hide_env_diff = true;
  };
}
