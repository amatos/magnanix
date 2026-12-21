# Gaming

`den.aspects.gaming` (`modules/packages/gaming/gaming.nix`) is the gaming bundle. fortuna and magnus include it.
On macOS only Steam does anything; the rest is NixOS-only.

| Aspect                         | File                   | Platforms     | What it does                                                                 |
| ------------------------------ | ---------------------- | ------------- | ---------------------------------------------------------------------------- |
| `den.aspects.gaming.steam`     | `gaming/steam.nix`     | darwin, nixos | Steam: the Homebrew cask on macOS, `programs.steam` on NixOS                 |
| `den.aspects.gaming.gamemode`  | `gaming/gamemode.nix`  | nixos         | GameMode, and adds the user to the `gamemode` group                          |
| `den.aspects.gaming.lutris`    | `gaming/lutris.nix`    | nixos         | Lutris, a game manager with install scripts for games outside Steam          |
| `den.aspects.gaming.mangohud`  | `gaming/mangohud.nix`  | nixos         | MangoHud, the FPS and load overlay                                           |
| `den.aspects.gaming.winewow64` | `gaming/winewow64.nix` | nixos         | Wine in WoW64 mode (`wineWow64Packages.stableFull`), for games outside Steam |

A host that wants only part of it can include the sub-aspects on their own.

## World of Warcraft

`den.aspects.gaming.worldOfWarcraft` (`gaming/world-of-warcraft.nix`) gathers what the game needs. fortuna and
magnus include it.

| Aspect                               | File                           | Platforms     | What it does                                                                          |
| ------------------------------------ | ------------------------------ | ------------- | ------------------------------------------------------------------------------------- |
| `den.aspects.gaming.worldOfWarcraft` | `gaming/world-of-warcraft.nix` | darwin, nixos | Includes the aspects below; on NixOS, opens TCP 47811 and mDNS to the LAN             |
| `den.aspects.gaming.lutris`          | `gaming/lutris.nix`            | nixos         | Lutris, for the Battle.net prefix (see [Battle.net](#battlenet-eg-world-of-warcraft)) |
| `den.aspects.gaming.winewow64`       | `gaming/winewow64.nix`         | nixos         | Wine in WoW64 mode                                                                    |
| `den.aspects.macos.battleNet`        | `battle-net.nix`               | darwin        | The Battle.net Homebrew cask                                                          |
| `den.aspects.gaming.curseForge`      | `gaming/curseforge.nix`        | darwin        | The CurseForge Homebrew cask, Overwolf's addon manager                                |
| `den.aspects.gaming.wowup`           | `gaming/wowup.nix`             | darwin, nixos | WowUp, the addon manager: `wowup-cf` (unfree) on NixOS, the cask on macOS             |

The firewall rules allow `lanSubnet` (`modules/den/_variables.nix`) on TCP 47811 and UDP 5353, plus link-local IPv6
on UDP 5353. They're NixOS-only: the macOS application firewall filters by app rather than by port.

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

## Lutris

Lutris manages games outside Steam. Its install scripts create a Wine prefix per game and add DXVK and VKD3D-Proton,
which the system Wine above lacks. The nixpkgs package runs in an FHS environment, so the Wine runners Lutris
downloads (under `~/.local/share/lutris/runners`) work without changes.

### Battle.net (e.g. World of Warcraft)

1. In Lutris, add a game by searching the Lutris website for _Battle.net_, and run its install script. It downloads
   the installer and sets up the prefix.
2. Sign in and install the game from the Battle.net launcher.
3. For GameMode and MangoHud, turn them on under the game's **Configure > System options** (Lutris's equivalent of
   Steam's launch options). Games started from the launcher inherit them.

Blizzard doesn't support Linux officially, but tolerates Wine and Proton.

## WowUp

WowUp manages World of Warcraft addons. nixpkgs only has the CurseForge edition (`wowup-cf`, unfree), which gets
addons from CurseForge as well as WowUp's other sources. It's a native Linux app, so it runs outside Wine. nixpkgs
builds it for x86_64-linux only, so macOS gets the standard edition from the `wowup` Homebrew cask, and CurseForge
addons there come from the CurseForge app.

On first start, add the game's folder: the `World of Warcraft` folder inside the Battle.net prefix Lutris created,
under `drive_c/Program Files (x86)/`. WowUp finds the installed flavors (`_retail_`, `_classic_` and so on) inside
it.
