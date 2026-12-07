# Gaming

`den.aspects.gaming` (`modules/packages/gaming/gaming.nix`) is the gaming bundle. fortuna and magnus include it.
On macOS only Steam does anything; the rest is NixOS-only.

| Aspect                         | File                   | Platforms     | What it does                                                                 |
| ------------------------------ | ---------------------- | ------------- | ---------------------------------------------------------------------------- |
| `den.aspects.gaming.steam`     | `gaming/steam.nix`     | darwin, nixos | Steam: the Homebrew cask on macOS, `programs.steam` on NixOS                 |
| `den.aspects.gaming.gamemode`  | `gaming/gamemode.nix`  | nixos         | GameMode, and adds the user to the `gamemode` group                          |
| `den.aspects.gaming.mangohud`  | `gaming/mangohud.nix`  | nixos         | MangoHud, the FPS and load overlay                                           |
| `den.aspects.gaming.winewow64` | `gaming/winewow64.nix` | nixos         | Wine in WoW64 mode (`wineWow64Packages.stableFull`), for games outside Steam |

A host that wants only part of it can include the sub-aspects on their own.

## Steam on NixOS

- `gamescopeSession` adds a **Steam** session to the login screen: Big Picture inside gamescope, for playing from the
  couch without the desktop.
- The firewall is open for Remote Play (`remotePlay.openFirewall`) and for copying installed games between machines
  on the LAN (`localNetworkGameTransfers.openFirewall`).
- Proton-GE (`proton-ge-bin`) is installed as an extra compatibility tool. Pick it per game under
  **Properties > Compatibility**.

Streaming to magnus without anyone at fortuna is separate: see [Game streaming](game-streaming.md).

## Launch options

GameMode and MangoHud are off until a game asks for them. Set them in a game's **Properties > Launch Options**:

```text
gamemoderun mangohud %command%
```

`gamemoderun` asks for the performance CPU governor and higher priority while the game runs; GameMode only renices
games for members of the `gamemode` group, which the aspect takes care of. `mangohud` shows the overlay
(Right Shift + F12 toggles it).

## Wine

The WoW64 build runs 32-bit Windows programs through the 64-bit Wine, without 32-bit Linux libraries. `stableFull`
is the stable release with the optional features (Wayland, GStreamer, CUPS and the like) built in. Run a program
with `wine program.exe`; the default prefix is `~/.wine`.
