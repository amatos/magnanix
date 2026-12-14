# OpenDeck

`den.aspects.opendeck` (`modules/packages/opendeck.nix`), included by fortuna, installs
[OpenDeck](https://github.com/nekename/OpenDeck), Stream Deck software for Linux that runs Elgato's own Stream Deck
plugins. It is NixOS-only; on macOS, `den.aspects.elgato` installs Elgato's Stream Deck app.

- **Source:** the community [opendeck-nix](https://github.com/Kitt3120/opendeck-nix) flake, the `opendeck` input.
  nixpkgs doesn't have OpenDeck yet ([NixOS/nixpkgs#358223](https://github.com/NixOS/nixpkgs/pull/358223) waits on a
  Deno build helper) and upstream ships no flake. The flake has no binary cache, so fortuna builds OpenDeck itself
  and pushes it to Attic.
- **nixpkgs:** the input keeps its own nixpkgs (`autoFollow = false`) instead of following ours. Its README warns
  that following causes hash mismatches in its fixed-output derivations.
- **Installed:** the flake's NixOS module (`programs.opendeck.enable`) adds OpenDeck to the system packages and its
  udev rules, which give the logged-in user access to Stream Decks.

OpenDeck replaces Boatswain and streamdeck-ui, which `den.aspects.elgato` used to install on NixOS. Only one app can
hold a Stream Deck at a time, so don't run another Stream Deck app next to OpenDeck. On NixOS, `elgato` now installs
only the Key Light tools.

Plugins that run their own binaries may not work on NixOS (see
[opendeck-nix#6](https://github.com/Kitt3120/opendeck-nix/issues/6)).

## Updating

The weekly input update moves it with the rest of the flake. To update it alone, run `nix flake update opendeck`.
