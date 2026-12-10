# Aspect:    den.aspects.claude, den.aspects.delta
# Platforms: home-manager, darwin
# Purpose:   AI coding tools, configured by the github:amatos/ai-config Home
#            Manager module: Claude Code (CLI, with its agents, slash commands,
#            global rules and settings.json defaults) and Zed's Delta. Adds
#            the macOS apps as casks.
#
# Notes:
# - The rules, agents and commands live in ai-config's content/ directory, and
#   the module's options are documented in its README. Edit them there, then
#   `nix flake update ai-config`. To try changes before pushing, add
#   `--override-input ai-config path:$HOME/Developer/ai-config` to the switch.
# - Delta: the `zed-delta` cask on macOS; on Linux, the official delta-nix
#   flake, installed by ai-config as `zed-delta` because its `delta` would
#   clash with git's delta pager.
{ den, inputs, ... }:
let
  aiConfig = inputs.ai-config.homeManagerModules.default;
in
{
  flake-file.inputs = {
    ai-config = {
      url = "github:amatos/ai-config";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };

    # Official Delta flake (Linux binaries only: x86_64-linux and aarch64-linux).
    # Follows our nixpkgs so Delta uses the host's glibc/graphics stack.
    delta = {
      url = "github:zed-industries/delta-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  den.aspects.claude = {
    includes = [
      (den.provides.unfree [
        "claude-code"
        "claude-usage-tracker"
      ])
    ];

    homeManager = {
      imports = [ aiConfig ];
      ai.claude.enable = true;
    };

    darwin.homebrew.casks = [
      "claude"
      "claudebar"
    ];
  };

  den.aspects.delta = {
    homeManager =
      { pkgs, ... }:
      {
        imports = [ aiConfig ];
        ai.delta = {
          enable = true;
          package =
            pkgs.lib.mkIf pkgs.stdenv.hostPlatform.isLinux
              inputs.delta.packages.${pkgs.stdenv.hostPlatform.system}.delta;
        };
      };

    darwin.homebrew.casks = [ "zed-delta" ];
  };
}
