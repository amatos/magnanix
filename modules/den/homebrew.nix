# Aspect:    den.aspects.macos.homebrew (added to every host via den.default.includes)
# Platforms: darwin
# Purpose:   Installs and manages Homebrew itself through nix-homebrew, so that
#            other aspects can declare homebrew.casks / brews / masApps.
#
# Notes:
# - onActivation.cleanup = "zap": anything installed with brew but not declared
#   in this flake is uninstalled, with its app data, on every switch. Install
#   casks by adding them to an aspect, not with `brew install`.
{ den, inputs, ... }:
{
  # nix-homebrew installs and manages Homebrew itself on macOS. Only the `darwin`
  # class is defined, so NixOS hosts are unaffected.
  den.aspects.macos.homebrew = {
    darwin.imports = [ inputs.nix-homebrew.darwinModules.nix-homebrew ];

    includes = [
      # Needs a user, so it only applies where a host has users.
      (
        { user, ... }:
        {
          darwin = {
            homebrew = {
              enable = true;
              # Leave casks that update themselves (auto_updates) or have no version
              # (version :latest) to their own updaters. Upgrading them here can fail after
              # brew has already removed the old app, which fails the switch and leaves the
              # app missing. See also HOMEBREW_NO_UPGRADE_AUTO_UPDATES_CASKS below.
              greedyCasks = false;
              onActivation = {
                # Homebrew is fully declarative: on every switch, `brew bundle` uninstalls
                # any formula or cask not declared here, together with its app data
                # (`zap`), so removing a cask from the config removes it from the machine.
                cleanup = "zap";
                # Every switch upgrades outdated formulae and casks, except casks that
                # update themselves (see greedyCasks above).
                upgrade = true;
                # autoUpdate stays off: brew re-executes itself after auto-updating, and
                # nix-homebrew's brew wrapper drops /opt/homebrew/bin from HOMEBREW_PATH on
                # that re-exec, so `brew bundle` can't find mas and every masApps entry fails.
                # https://github.com/zhaofengli/nix-homebrew/issues/189 (fix: PR #194)
                # Refresh only the version list instead, which needs no re-exec; without it a
                # switch compares against whatever list brew last downloaded. Third-party
                # taps are not refreshed.
                extraEnv.HOMEBREW_FORCE_API_AUTO_UPDATE = "1";
                # Without this, brew still upgrades an auto_updates cask when the installed
                # app is older than the cask, even though greedyCasks is off.
                extraEnv.HOMEBREW_NO_UPGRADE_AUTO_UPDATES_CASKS = "1";
              };
            };
            nix-homebrew = {
              enable = true;
              user = user.userName;
            };
          };
        }
      )
    ];
  };

  # nix-homebrew installs and manages Homebrew itself on macOS
  flake-file.inputs.nix-homebrew.url = "github:zhaofengli/nix-homebrew";

  den.default.includes = [ den.aspects.macos.homebrew ];
}
