# Aspect:    den.aspects.t3code
# Platforms: darwin, nixos
# Purpose:   T3 Code, a desktop and web GUI for coding agents (Claude Code,
#            Codex and others): the `t3-code` Homebrew cask on macOS, and
#            t3code from nixpkgs' master branch on NixOS.
#
# Notes:
# - It drives agents that are already installed and signed in; Claude Code
#   comes from den.aspects.claude.
# - The `t3-code` cask is `auto_updates`, so T3 Code updates itself on macOS and
#   each switch leaves it alone.
# - NixOS: `t3code-desktop` starts the app and `t3` the server. Updates come
#   with the nixpkgs-master input, so don't use the in-app updater. The nixpkgs
#   wrapper turns telemetry off and adds Codex to the app's PATH.
# - nixpkgs-master is only for this package: nixpkgs-unstable was still on 0.1.8
#   without the fix for loading native modules on Linux. Once it has 0.1.17 or
#   later, drop the input and use pkgs.t3code.
{ inputs, ... }:
{
  # Nixpkgs' development branch, ahead of the channels
  flake-file.inputs.nixpkgs-master.url = "github:NixOS/nixpkgs/master";

  den.aspects.t3code = {
    darwin.homebrew.casks = [ "t3-code" ];

    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [
          inputs.nixpkgs-master.legacyPackages.${pkgs.stdenv.hostPlatform.system}.t3code
        ];
      };
  };
}
