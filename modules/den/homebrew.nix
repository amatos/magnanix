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
              onActivation = {
                # Homebrew is fully declarative: on every switch, `brew bundle` uninstalls
                # any formula or cask not declared here, together with its app data
                # (`zap`), so removing a cask from the config removes it from the machine.
                cleanup = "zap";
                # Every switch runs `brew update` and upgrades outdated formulae and casks.
                # Casks that update themselves (auto_updates / version :latest) are left
                # alone, since greedyCasks is not set.
                autoUpdate = true;
                upgrade = true;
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
