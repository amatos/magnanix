# Aspect:    none (plain data, not a module; import-tree skips `_` files)
# Platforms: n/a
# Purpose:   The branch or tag each core flake input tracks, in one place so
#            they can be moved between unstable and stable together.
#
# Notes:
# - Read with `import ./_versions.nix`. The input declarations themselves
#   (follows, autoFollow, comments) stay next to the aspect that uses them.
# - Two channels: hosts track unstable (nixpkgs, home-manager, nix-darwin)
#   unless they set `channel = "stable"` (see ./channels.nix), which uses
#   nixpkgs-nixos-stable and home-manager-stable instead.
# - Each channel's inputs must be on matching releases. When a new NixOS
#   release is out, move nixpkgs-nixos-stable, nixpkgs-darwin-stable and
#   home-manager-stable together, e.g. "nixos-27.05", "nixpkgs-27.05" and
#   "release-27.05" (support for the old one ends about a month after the new
#   one is released).
# - After changing a value, run `nix run .#write-flake`.
# - This is not the place for stateVersion: that is set per host and user
#   at install time and should not change on upgrades.
{
  # Unstable channel: desktops (magnus, fortuna) and the default test VMs.

  # github:NixOS/nixpkgs
  nixpkgs = "nixpkgs-unstable";

  # github:nix-community/home-manager
  home-manager = "master";

  # github:nix-darwin/nix-darwin (magnus only, so it has no stable twin)
  nix-darwin = "master";

  # Stable channel: servers (huginn, muninn, tenabrae), nixostron-stable-* and minixos-*.

  # github:NixOS/nixpkgs ("nixos-YY.MM": only advances once NixOS's tests pass)
  nixpkgs-nixos-stable = "nixos-26.11";

  # github:NixOS/nixpkgs for a stable Mac ("nixpkgs-YY.MM": gated on package
  # builds, not NixOS's tests; replaced "nixpkgs-YY.MM-darwin" in 26.11). No
  # host uses it yet.
  nixpkgs-darwin-stable = "nixpkgs-26.11";

  # github:nix-community/home-manager ("release-YY.MM", matching nixpkgs-nixos-stable)
  home-manager-stable = "release-26.11";

  # github:DeterminateSystems/determinate, which also sets the Nix version
  # (pin a release with a tag, e.g. "v3.24.2")
  determinate = "v3.26.0";
}
