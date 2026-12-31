# macOS

## macOS defaults

`modules/packages/darwin/` holds one aspect per System Settings area, under `den.aspects.darwin.*`:
`controlCenter`, `finder`, `loginWindow`, `menuExtraClock`, `nsGlobalDomain`, `screencapture`,
`screenSaver`, `softwareUpdate` and `trackpad`. `appPreferences` sets preferences for built-in apps: the print queue
app quits when its jobs finish, and Calendar shows week numbers. Each sets `system.defaults.*` through the `darwin` class (and
`CustomUserPreferences` for keys nix-darwin has no option for). `darwin.nix` bundles them as
`den.aspects.darwin.customizations`, which `base` includes, so they apply to every macOS host.

- `den.aspects.alberth.macos.dock` (`modules/users/alberth/dock.nix`) is the exception: it belongs to alberth rather
  than applying to every macOS host, so hosts without alberth keep the default Dock. It's bundled with alberth's
  Mac apps in `den.aspects.alberth.macDesktop` (`modules/users/alberth/mac-desktop.nix`), which a host opts into
  from `den.aspects.<host>.provides.alberth`, next to `den.batteries.primary-user`.
- `dock` and `screencapture` build paths such as `/Users/<name>/Downloads` from `system.primaryUser`, which each
  host sets with `den.batteries.primary-user`.
- `screencapture` creates its target directory (`~/Pictures/Screenshots/unsorted`) in a `postActivation` script,
  because nix-darwin doesn't and macOS ignores a missing location.
- The Dock's `persistent-apps` list is declarative: manual Dock changes are overwritten on the next switch.
  Orion comes from Home Manager (`~/Applications/Home Manager Apps`); Helium, Zed, Delta and Claude are Homebrew
  casks; iTerm is installed by hand.
- New files must be tracked by git (`git add`) before a plain `.#` flake reference can see them.

### Keyboard repeat

`nsGlobalDomain.nix` sets both key repeat values in units of about 15 ms:

| Key                | Value | Meaning                                                        |
| ------------------ | ----- | -------------------------------------------------------------- |
| `InitialKeyRepeat` | `68`  | hold a key about 1 s (68 × 15 ms) before it starts repeating   |
| `KeyRepeat`        | `6`   | about 90 ms between repeats (6 × 15 ms), ~11 characters/second |

Lower is faster for both. System Settings > Keyboard only offers slider notches (its shortest delay is 15 and its
fastest rate is 2); smaller values can only be set through `defaults` or this file. Apple's stock values differ
between macOS versions and sources disagree on them, so check a machine with `defaults read -g InitialKeyRepeat`
and `defaults read -g KeyRepeat` rather than trusting a documented default.

### Control Center

`controlCenter.nix` uses nix-darwin's `system.defaults.controlcenter.*`: `true` shows a module's icon in the menu
bar, `false` hides it, and leaving the option unset keeps macOS's own choice. Bluetooth, Sound, Focus and Now
Playing are shown; Display and the battery percentage are hidden.

### Software updates

`softwareUpdate.nix` has macOS check for updates, download them in the background and install them, for both
macOS itself and App Store apps (including those `mas` installed). Homebrew casks aren't covered; they update
[on each switch](#homebrew-updates) or through their own updaters. nix-darwin only has an option for `AutomaticallyInstallMacOSUpdates`, so
the rest are set with `CustomSystemPreferences`, keyed by the domain's full path
(`/Library/Preferences/com.apple.SoftwareUpdate`, `/Library/Preferences/com.apple.commerce`). Activation runs
`defaults write` as root, so a bare domain name would write to root's own preferences and change nothing.
The App Store keys come from [jpe-nix/nix-darwin](../README.md#credits).

## Application firewall

`den.aspects.macos.firewall` (`modules/packages/firewall.nix`), included by `base`, turns on the macOS application
firewall (System Settings > Network > Firewall) on every macOS host, in stealth mode, so the Mac doesn't answer
pings or probes of closed ports. It handles incoming connections; [Little Snitch](#little-snitch) handles outgoing
ones.

Signed software may accept connections without asking: Apple's own (sshd for Remote Login, Screen Sharing) and
downloaded apps with a valid Developer ID. A listener without such a signature, which includes most Nix-built
servers, is blocked, or macOS asks the first time it listens; allow it under Firewall > Options.

To turn the firewall off on one host, move the include from `base` to the hosts that keep it, then turn the
firewall off in System Settings on that host: once the aspect is gone, nix-darwin stops touching it. Setting
`networking.applicationFirewall.enable = false` alone isn't enough while the aspect's other options are set,
because every one of `socketfilterfw`'s setters turns the firewall back on.

Adapted from [jpe-nix/nix-darwin](../README.md#credits).

## Homebrew updates

Every switch upgrades outdated formulae and most casks (`modules/den/homebrew.nix`):

- **Casks that update themselves are left alone.** `homebrew.greedyCasks` is off and
  `HOMEBREW_NO_UPGRADE_AUTO_UPDATES_CASKS` is set, so a switch installs casks that are `auto_updates` or have no
  version (`version :latest`) but never upgrades them. Upgrading them can fail after Homebrew has already removed the
  old app, which fails the switch and leaves the app missing. If that happens, run
  `brew uninstall --cask --force <cask>` (without `--zap`, which deletes the app's data), then switch again.
- **The version list is refreshed first.** `HOMEBREW_FORCE_API_AUTO_UPDATE` downloads Homebrew's current list of
  formulae and casks. Homebrew's full auto-update stays off, because with nix-homebrew it makes every App Store app
  fail ([nix-homebrew#189](https://github.com/zhaofengli/nix-homebrew/issues/189)).
- **Third-party taps aren't refreshed.** Run `brew update` to pick up new versions from them.

## Homebrew commands and PATH

Homebrew's `bin` directory gets onto `PATH` only through `brew shellenv` in nix-darwin's `/etc/zshrc` (and the
bash/fish equivalents). A macOS update replaces `/etc/zshrc` and `/etc/zprofile` with Apple's defaults, so until the
next switch, new shells have no `/opt/homebrew/bin`, and Nushell never has it. Anything this repo runs from a
Homebrew cask or formula therefore uses the full path:

| Command | Used in                                                        | Path                    |
| ------- | -------------------------------------------------------------- | ----------------------- |
| `zed`   | `VISUAL` (`modules/packages/zed/zed.nix`)                      | `/opt/homebrew/bin/zed` |
| `op`    | shell completions (`modules/packages/1password/1password.nix`) | `/opt/homebrew/bin/op`  |
| `tag`   | yazi's mactag plugin (`modules/packages/yazi.nix`)             | `/opt/homebrew/bin/tag` |

Do the same for any new Homebrew command the configuration calls. After a macOS update, run `apply-configuration`
to restore `/etc/zshrc` and `/etc/zprofile`, then open a new shell.

## Mouse buttons

macOS ignores the extra side buttons (buttons 4 and 5) on most third-party mice, so they don't go back and forward
in browsers or Finder. `den.aspects.macos.macMouseFix` (`modules/packages/mac-mouse-fix.nix`), included by
`alberth.macDesktop`, installs the Mac Mouse Fix Homebrew cask to make them work.

After the first switch:

1. Open Mac Mouse Fix and give it Accessibility permission (System Settings > Privacy & Security >
   Accessibility).
2. In its Buttons tab, check that clicking buttons 4 and 5 is set to Back and Forward.

Mac Mouse Fix's settings live in the app, not in this repo. It's a paid app after a free trial.

## App inspection

`den.aspects.macos.appInspection` (`modules/packages/app-inspection.nix`), included by `alberth.macDesktop`,
installs three Homebrew casks for checking apps and installers before trusting them:

| App                | Cask                 | What it shows                                                         |
| ------------------ | -------------------- | --------------------------------------------------------------------- |
| Apparency          | `apparency`          | an app bundle's signature, notarization, entitlements and components  |
| Suspicious Package | `suspicious-package` | a `.pkg` installer's files and install scripts, without installing it |
| What's Your Sign?  | `whatsyoursign`      | any file's code-signing information, from Finder's context menu       |

What's Your Sign? works through a Finder extension: after the first switch, open the app once, then turn the
extension on in System Settings > General > Login Items & Extensions if Finder's context menu doesn't show
"Signing Info".

## Black Ink

`den.aspects.macos.blackInk` (`modules/packages/black-ink.nix`), included by `alberth.macDesktop`, installs
[Black Ink 2](https://redsweater.com/blackink/) by Red Sweater. Black Ink downloads, solves and prints crossword
puzzles. It's the `black-ink` Homebrew cask, in `/Applications`. The cask is `auto_updates`, so the app updates itself
and each switch leaves it alone. Enter the licence in the app after the first switch.

> [!NOTE]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`). That moves Black Ink's sandbox container,
> `~/Library/Containers/com.red-sweater.blackink2`, to the Trash.

## Default Folder X

`den.aspects.macos.defaultFolderX` (`modules/packages/default-folder-x.nix`), included by `alberth.macDesktop`,
installs St. Clair Software's Default Folder X, which adds recent and favourite folders, quick navigation and file
info to every app's Open and Save dialogs. It isn't in nixpkgs, so it's the `default-folder-x` Homebrew cask, which
updates itself (the cask is `auto_updates`; each switch leaves it alone).

Only the app comes from this repo. On first launch, grant it Accessibility access in System Settings > Privacy &
Security when it asks, and turn on its Finder extensions if you want its toolbar buttons. Its favourites and
settings live in the app. Default Folder X is paid; enter the licence in the app.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves Default Folder X's settings,
> favourites and recent-folder history (in `~/Library/Application Support/com.stclairsoft.DefaultFolderX6` and its
> preferences) to the Trash.

## DeltaSnap

`den.aspects.macos.deltaSnap` (`modules/packages/deltasnap.nix`), included by `alberth.macDesktop`, installs
[DeltaSnap](https://scaleninja.com/deltasnap/), which takes, schedules, compares and restores APFS snapshots from an
app, Finder or the `dsnap` command. It isn't in nixpkgs or homebrew-cask, so the aspect declares the developers' tap,
`scaleninja/tap`, and installs the cask by its full name, `scaleninja/tap/deltasnap`.

DeltaSnap needs macOS 15 or later and updates itself (the cask is `auto_updates`; each switch leaves it alone). Only
the app comes from this repo. Open it once and approve its background helper, which also links `dsnap` and `deltasnap`
into `/usr/local/bin`. DeltaSnap is paid, with a 30-day trial; enter the licence in the app.

> [!WARNING]
> Before removing the aspect, run Assistant > Uninstall and Disable DeltaSnap in the app: the cask doesn't unregister
> its background services or remove its command links. Removing the aspect then zaps the cask
> (`onActivation.cleanup = "zap"`), which moves DeltaSnap's settings and app data to the Trash.

## Drop Down

`den.aspects.macos.dropDown` (`modules/packages/drop-down.nix`), included by `alberth.macDesktop`, installs
[Drop Down](https://getdropdown.app), which moves the menu bar icons you choose into a panel under one chevron. It
needs Apple silicon and macOS Sequoia or later. It isn't in nixpkgs or homebrew-cask, so it's packaged locally in
`pkgs/drop-down.nix` from the developer's `.dmg` and installed with nix-darwin, in `/Applications/Nix Apps`. On
macOS 27, Drop Down only hides icons when it runs from `/Applications` or a folder inside it, so Home Manager's
`~/Applications` wouldn't work.

nix-darwin copies the app from the Nix store on every switch, so don't use Drop Down's in-app updater. To update,
follow the steps at the top of `pkgs/drop-down.nix` (bump `version`, `build` and the hash), then switch.

Only the app comes from this repo. Its settings live in the app, as do its permissions and licence.

## Hazel

`den.aspects.macos.hazel` (`modules/packages/hazel.nix`), included by `alberth.macDesktop`, installs Noodlesoft's
Hazel, which files things automatically by rules set per watched folder. It isn't in nixpkgs, so it's the `hazel`
Homebrew cask.

Only the app comes from this repo. Hazel owns its rules (in `~/Library/Application Support/Hazel`) and rewrites
them itself, so they're kept in step between Macs with Hazel's Rule Sync instead: for each folder, choose Rule Sync
Settings from the Action menu and point it at a sync file in iCloud Drive ("Set up new sync file" on the first Mac,
"Use existing sync file" on the others, before adding rules there). Rule Sync doesn't carry whether each rule is
turned on, so rules arriving from another Mac start turned off. Hazel is paid; enter the licence in the app.

## Lingon Pro

`den.aspects.macos.lingonPro` (`modules/packages/lingon-pro.nix`), included by `alberth.macDesktop`, installs Peter
Borg's Lingon Pro, a front end for launchd that starts apps and runs scripts or commands at login, on a schedule or
when something changes. It isn't in nixpkgs, so it's the `lingon-pro` Homebrew cask, which needs macOS Sonoma or
later and updates itself (the cask is `auto_updates`; each switch leaves it alone).

Only the app comes from this repo. The jobs you make with it are ordinary launchd plists that Lingon writes and
loads itself, so they aren't declared here and aren't kept in step between Macs. A job that every Mac should have
belongs in the flake as a `launchd` agent instead. Lingon Pro is paid; enter the licence in the app.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves Lingon Pro's preferences and
> caches to the Trash. The jobs it created stay in place and keep running; remove them in Lingon first if you don't
> want them.

## Little Snitch

`den.aspects.macos.littleSnitch` (`modules/packages/little-snitch.nix`), included by `alberth.macDesktop`, installs
Objective Development's Little Snitch, an application firewall that asks before an app makes an outgoing connection.
It isn't in nixpkgs, so it's the `little-snitch` Homebrew cask, which needs macOS Sonoma or later and updates itself
(the cask is `auto_updates`; each switch leaves it alone).

Only the app comes from this repo. On first launch, allow its network extension in System Settings when macOS asks.
Rules are kept by Little Snitch itself; to move them to another Mac, export them from the app or subscribe to rule
groups. Little Snitch is paid; enter the licence in the app.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves Little Snitch's rules, settings
> and logs (in `/Library/Little Snitch`, `~/Library/Application Support/Little Snitch` and its preferences) to the
> Trash. Export the rules first if you want to keep them.

## MarsEdit

`den.aspects.macos.marsEdit` (`modules/packages/marsedit.nix`), included by `alberth.macDesktop`, installs
[MarsEdit](https://redsweater.com/marsedit/) by Red Sweater. MarsEdit writes, previews and publishes blog posts to
WordPress and other blogging services. It's the `marsedit` Homebrew cask, in `/Applications`. The cask is
`auto_updates`, so the app updates itself and each switch leaves it alone. MarsEdit is paid after a free trial;
enter the licence in the app.

> [!NOTE]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`). That moves MarsEdit's sandbox containers and
> caches to the Trash. The zap also matches paths that other Red Sweater apps share:
> `~/Library/Application Scripts/com.red-sweater.*` and `~/Library/Group Containers/493CVA9A35.com.red-sweater`. If
> Black Ink stays installed, it loses whatever it keeps there.

## Adobe Creative Cloud

`den.aspects.macos.adobeCreativeCloud` (`modules/packages/adobe-creative-cloud.nix`), included by magnus, installs
the Adobe Creative Cloud app. It isn't in nixpkgs, so it's the `adobe-creative-cloud` Homebrew cask, which runs
Adobe's installer silently with sudo; the switch that installs it may ask for an admin password.

Only the Creative Cloud app comes from this repo. Sign in to the Adobe account in it, then install Photoshop,
Lightroom and the other Adobe apps from there; Creative Cloud installs, updates and licenses them, and updates
itself.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves `~/Creative Cloud Files` to the
> Trash along with Adobe's settings. Check that everything there has synced first.

## AlDente

`den.aspects.macos.alDente` (`modules/packages/aldente.nix`), included by magnus, installs AppHouseKitchen's
AlDente, which caps the MacBook's charge level to extend battery life. It's the `aldente` Homebrew cask, in
`/Applications`.

AlDente updates itself (the cask is `auto_updates`; each switch leaves it alone).

After the first switch, open AlDente and let it install its privileged helper, which it needs to control charging.
AlDente Pro's licence is entered in the app.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which removes the privileged helper and moves
> AlDente's preferences and charging statistics to the Trash.

## Alfred

`den.aspects.macos.alfred` (`modules/packages/alfred.nix`), included by magnus, installs Alfred 6, the launcher and
productivity app. It's the `alfred` Homebrew cask: nixpkgs' `alfred` is an unrelated Linux mesh-networking tool.

Alfred updates itself (the cask is `auto_updates`; each switch leaves it alone). The `alfred` cask follows the
current major version; when Alfred 7 ships, the cask moves to it and Alfred 6 stays available as `alfred@6`, so pin
that if the upgrade licence hasn't been bought. Enter the Powerpack licence in the app, and to keep workflows and
snippets across Macs, point Advanced > Syncing at a folder in iCloud Drive or Dropbox.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves
> `~/Library/Application Support/Alfred` (workflows, snippets, clipboard history) to the Trash. Settings in a sync
> folder are kept.

## Arq

`den.aspects.macos.arq` (`modules/packages/arq.nix`), included by magnus, installs Haystack Software's
[Arq](https://www.arqbackup.com/), which backs up the Mac to cloud storage, a NAS or an external drive. It isn't in
nixpkgs or the App Store, so it's the `arq` Homebrew cask. The cask runs Arq's `.pkg` installer, so the switch that
installs it may ask for an admin password. It also links Arq's `arqc` command-line tool. Arq updates itself (the cask
is `auto_updates`; each switch leaves it alone).

Only the app comes from this repo. Enter the licence, then add backup destinations and plans in the app; they live
with Arq's background agent, not here. Give Arq Full Disk Access in System Settings > Privacy & Security if it asks, or
backups will skip protected folders.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which stops Arq's agent and moves its backup
> plans, destination settings and caches (in `/Library/Application Support/ArqAgent` and `~/Library/Arq`) to the
> Trash. Backups already stored at a destination are kept and can be restored after adopting them in a new install.

## AutoMounter Helper

`den.aspects.macos.automounterHelper` (`modules/packages/automounter-helper.nix`), included for alberth on magnus,
installs [AutoMounter Helper](https://www.pixeleyes.co.nz/automounter/helper/), the companion to AutoMounter that lets
it mount network shares at custom locations. It's the `automounterhelper` Homebrew cask.

The cask is a manual installer: brew only stages `AutoMounterHelper.app` in the Caskroom. The aspect does what the
app's Install button would, as part of Home Manager activation (which runs after `brew bundle`): it copies the newest
Caskroom build to `~/Library/AutoMounterHelper` when the build differs, removes its quarantine, registers it with Launch
Services, and writes and loads the `nz.co.pixeleyes.AutoMounterHelper` LaunchAgent. Cask upgrades are picked up on the
next switch, and nothing has to be opened by hand. The installer's licence agreement is skipped.

The LaunchAgent is written by the activation script rather than `launchd.agents`, because Home Manager would wrap the
program in `/bin/sh -c wait4path` and it would no longer match the one the installer writes.

> [!NOTE]
> Removing the aspect uninstalls the cask, which unloads and deletes the LaunchAgent and moves
> `~/Library/AutoMounterHelper` to the Trash. AutoMounter itself and its share settings are untouched.

## BetterDisplay

`den.aspects.macos.betterDisplay` (`modules/packages/betterdisplay.nix`), included for alberth on magnus, installs
[BetterDisplay](https://betterdisplay.pro/), the display management tool, as the `betterdisplay` Homebrew cask. The
cask updates itself; a Pro license is entered in the app.

## BetterZip

`den.aspects.macos.betterZip` (`modules/packages/betterzip.nix`), included for alberth on magnus, installs
[BetterZip](https://macitbetter.com/), an archive utility for creating, browsing and extracting archives. It's the
`betterzip` Homebrew cask, in `/Applications`, and also links the `betterzip` command-line tool. It needs macOS
Ventura or later and updates itself (the cask is `auto_updates`; each switch leaves it alone). Enter the licence
in the app after the first switch.

> [!NOTE]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves BetterZip's preferences, caches
> and its Finder and Quick Look extensions' containers to the Trash.

## Discord

`den.aspects.macos.discord` (`modules/packages/discord.nix`), included by magnus, installs Discord's native macOS
client. It's the `discord` Homebrew cask, in `/Applications`, and updates itself (the cask is `auto_updates`;
each switch leaves it alone). Sign in to the Discord account in the app after the first switch.

> [!NOTE]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves `~/Library/Application Support/discord`
> and Discord's preferences and caches to the Trash, signing you out. Messages and servers are kept on Discord's
> servers.

## Firelink

`den.aspects.macos.firelink` (`modules/packages/firelink.nix`), included for alberth on magnus, installs
[Firelink](https://github.com/nimbold/Firelink), a download manager for segmented and multi-mirror downloads,
BitTorrent, media playlists and browser capture. It isn't in nixpkgs or homebrew-cask, so it's packaged locally in
`pkgs/firelink.nix` from the release's `.app.tar.gz` and installed with Home Manager (in
`~/Applications/Home Manager Apps`).

Home Manager copies the app from the Nix store on every switch, so anything Firelink's in-app updater installs is
replaced at the next switch. To update, follow the steps at the top of `pkgs/firelink.nix` (bump `version` and the two
hashes), then switch.

Upstream signs the app ad hoc and doesn't notarize it (`spctl` rejects it). Files Nix downloads aren't quarantined,
so Gatekeeper doesn't block it at launch.

## Hammerspoon 2

`den.aspects.macos.hammerspoon2` (`modules/packages/hammerspoon2.nix`), included by `alberth.macDesktop`, installs
[Hammerspoon 2](https://github.com/Hammerspoon/Hammerspoon2), the JavaScript rewrite of the Hammerspoon desktop
automation tool, and its `hs2` command. It isn't in nixpkgs or homebrew-cask, so the aspect declares the developers'
tap, `hammerspoon/tap`, and installs the cask by its full name, `hammerspoon/tap/hammerspoon2`.

Hammerspoon 2 needs macOS 27 or later and updates itself (the cask is `auto_updates`; each switch leaves it alone).
Its configuration, in `~/.config/Hammerspoon2`, isn't managed by this repo.

> [!NOTE]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves Hammerspoon 2's preferences and
> caches to the Trash. `~/.config/Hammerspoon2` is kept.

## Harbor

`den.aspects.macos.harbor` (`modules/packages/harbor.nix`), included for alberth on magnus, installs
[Harbor](https://github.com/thsnkhn/harbor), a native download manager for direct links, magnet links and torrents.
It isn't in nixpkgs or homebrew-cask, so the aspect declares the developer's tap, `thsnkhn/harbor`, and installs
the cask by its full name, `thsnkhn/harbor/harbor`. The tap has to be declared here: `cleanup = "zap"` also untaps
anything the flake doesn't declare.

Harbor needs macOS Sequoia or later and updates itself (the cask is `auto_updates`; each switch leaves it alone).

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves
> `~/Library/Application Support/Harbor` and Harbor's preferences to the Trash. Files it has already downloaded are
> kept.

## LibreOffice

`den.aspects.libreoffice` (`modules/packages/libreoffice.nix`), included by `alberth.macDesktop` and
`alberth.linuxDesktop`, installs [LibreOffice](https://www.libreoffice.org), the office suite. On macOS it's the
`libreoffice` Homebrew cask, in `/Applications`; the cask isn't `auto_updates`, so `brew upgrade` on each switch keeps
it current. On NixOS it's nixpkgs' `libreoffice`. nixpkgs' source build is Linux-only, and its macOS package,
`libreoffice-bin`, repackages the official app and trails upstream releases.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves LibreOffice's user profile
> (`~/Library/Application Support/LibreOffice`) and preferences to the Trash. Documents are kept.

## Obsidian

`den.aspects.obsidian` (`modules/packages/obsidian.nix`), included by `alberth.macDesktop` and `alberth.linuxDesktop`,
installs [Obsidian](https://obsidian.md), a Markdown notes app. It comes from nixpkgs (unfree) on both macOS and Linux,
through Home Manager's `programs.obsidian`. Home Manager sets `updateDisabled = true` in `obsidian.json`, so the app
doesn't update itself. Updates come with nixpkgs.

The aspect manages no vaults or settings yet. To manage them, set `programs.obsidian.vaults.<name>` (or
`defaultSettings` for every vault). These options cover `app.json`, appearance, core and community plugins, themes, CSS
snippets and hotkeys. Home Manager links these files read-only from the Nix store, so a setting it manages can't be
changed in the app.

The Obsidian Web Clipper for Safari is separate, in `macos.safariExtensions` (see [App Store apps](#app-store-apps)).

## OmniWM

`den.aspects.macos.omniwm` (`modules/packages/omniwm.nix`), included by `alberth.macDesktop`, installs
[OmniWM](https://omniwm.app), a tiling window manager with Niri-style scrolling columns and Hyprland-style Dwindle
layouts, and its `omniwmctl` command. It's the `omniwm` Homebrew cask, because nixpkgs' package trails OmniWM's
frequent releases.

The cask is `auto_updates`, so each switch leaves it alone. OmniWM checks for new releases daily and offers Install and
Relaunch, but never installs one unasked. Versions 0.9.7 and earlier can't install newer releases themselves: quit
OmniWM and run `brew upgrade --cask omniwm` once to get past them.

After the first switch, open OmniWM, grant it Accessibility and Input Monitoring when it asks, then click Start OmniWM.
Screen Recording is optional (window previews). OmniWM also needs "Displays have separate Spaces" (System Settings >
Desktop & Dock > Mission Control), which is on by default. To start it at login, use its own setting in Settings >
General.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves OmniWM's settings
> (`~/.config/omniwm`) and app data to the Trash.

## OrbStack

`den.aspects.macos.orbstack` (`modules/packages/orbstack.nix`) installs OrbStack from nixpkgs and keeps its
containers and machines on their own APFS volume. No host includes it at the moment (magnus stopped in #186); add it
back to a host's includes to install it again. When included, it works like this:

- On every switch (`extraActivation`), the `container-data-volume` script adds an APFS volume named
  `Container Data` to `disk3` (the internal container) if it doesn't exist yet, unlocks and mounts it at
  `/Volumes/Container Data` if needed, encrypts it if it isn't encrypted yet, and enables ownership on it. If this
  fails, for example because `disk3` isn't an APFS container, it prints a warning and the rest of the switch
  carries on.
- A `postActivation` script then creates `/Volumes/Container Data/OrbStack/<user>` (mode 700) for each of the
  host's users.
- Home Manager sets `data_dir` in `~/.orbstack/vmconfig.json` to that directory, keeping the file's other keys.
  This is the setting behind the app's Settings > Storage > Data location; `orb config` has no key for it.
  OrbStack picks it up the next time it starts.

The volume is FileVault-encrypted the same way the Nix installer encrypts the `Nix Store` volume: a random
passphrase is stored in the System keychain (account `Container Data`, service = the volume's UUID) before the
volume is encrypted with it. The volume is locked after every reboot, so the `org.nixos.container-data-volume`
launchd daemon runs the same script at boot to unlock and mount it (log: `/var/log/container-data-volume.log`).

> [!NOTE]
> After the first switch, the System keychain item (account `Container Data`) is the only copy of the volume's
> key. If it's deleted, the volume can't be unlocked and OrbStack's data on it is lost. Save the passphrase
> somewhere safe, such as 1Password:
>
> ```sh
> sudo security find-generic-password -a "Container Data" -w /Library/Keychains/System.keychain
> ```

Existing OrbStack data in `~/.orbstack/data` is not moved (activation warns if it exists).

## Raycast

`den.aspects.macos.raycast` (`modules/packages/raycast.nix`), included by `alberth.macDesktop`, installs
[Raycast](https://www.raycast.com) 2, a launcher and productivity app. It's the `raycast` Homebrew cask, which follows
the current major version and needs Apple silicon. nixpkgs packages it too, but Raycast updates itself, which it can't
do from the read-only Nix store. The cask is `auto_updates`, so each switch leaves it alone.

On magnus it's installed next to [Alfred](#alfred), so give each one its own hotkey.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves Raycast's settings
> (`~/.config/raycast`) and app data to the Trash.

## Transmission

`den.aspects.macos.transmission` (`modules/packages/transmission.nix`), included for alberth on magnus, installs
[Transmission](https://transmissionbt.com/), the open-source BitTorrent client. It's the `transmission` Homebrew cask,
in `/Applications`, and updates itself (the cask is `auto_updates`; each switch leaves it alone).

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves
> `~/Library/Application Support/Transmission` (the torrent list and resume data) and Transmission's preferences to
> the Trash. Files it has already downloaded are kept.

## WhatsApp

`den.aspects.whatsapp` (`modules/packages/whatsapp.nix`), included by magnus and `alberth.linuxDesktop`, installs
WhatsApp. On macOS it's Meta's native app, the `whatsapp` Homebrew cask, which updates itself (`auto_updates`; each switch
leaves it alone). Meta doesn't make a Linux client, so on NixOS it installs [Karere](https://github.com/tobagin/karere)
from nixpkgs, a GTK4 app that wraps WhatsApp Web. nixpkgs removed wasistlos (formerly whatsapp-for-linux) as
unmaintained and recommends Karere instead.

Link each one to your phone by scanning the QR code it shows on first launch.

> [!WARNING]
> Removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which deletes WhatsApp's local chat database on
> the Mac. Chats sync back from the phone after linking again.

## App Store apps

Mac App Store apps are installed by `brew bundle` through `mas` (`homebrew.masApps`), which needs you signed in to
the App Store. Each app, or group of related apps, is a `den.aspects.macos.*` aspect in `modules/packages/appstore/`;
Safari extensions have to be turned on in Safari > Settings > Extensions after the
first switch.

> [!NOTE]
> Removing an aspect doesn't uninstall its app: `onActivation.cleanup` only covers formulae, casks and taps, not `mas`
> apps. Delete the app from `/Applications` (or with `mas uninstall <id>`) yourself.

Groups:

| Aspect                   | Apps                                                                                                                                                         |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `macos.iwork`            | Pages, Keynote, Numbers                                                                                                                                      |
| `macos.microsoftOffice`  | Microsoft Word, Excel and PowerPoint; OneDrive                                                                                                               |
| `macos.appleDeveloper`   | Xcode, TestFlight, Developer, Swift Playground                                                                                                               |
| `macos.flexibits`        | Fantastical, Cardhop                                                                                                                                         |
| `macos.pixelmator`       | Pixelmator Pro, Photomator                                                                                                                                   |
| `macos.safariExtensions` | Auto HD FPS for YouTube, Kagi for Safari, Obsidian Web Clipper, Privacy.com for Safari, Sink It, StopTheMadness Pro, Turn Off the Lights for Safari, Vinegar |
| `macos.boardGames`       | Goban, Gomoku                                                                                                                                                |

Single apps: `acorn` (Acorn), `amphetamine` (Amphetamine), `autoMounter` (AutoMounter), `backgroundSwitcher`
(John's Background Switcher), `bookShelves` (BookShelves), `broadcasts` (Broadcasts), `codePeek` (Code Peek+),
`contactsSync` (Contacts Sync), `crystalFetch` (CrystalFetch), `darkroom` (Darkroom), `dropover` (Dropover), `due`
(Due), `flixFixer` (Flix Fixer), `hyperduck` (Hyperduck), `hyperspace`
(Hyperspace), `iris` (Iris), `ivory` (Ivory), `languageTool` (LanguageTool), `ledgerWallet` (Ledger Wallet), `mela`
(Mela), `nepTunes` (NepTunes), `paste` (Paste), `pastel` (Pastel), `reeder` (Reeder), `simpleComic` (Simple
Comic), `texStage` (TexStage), `things` (Things), `transmit` (Transmit), `velja` (Velja),
`windowsApp` (Windows App) and `zavala` (Zavala), all under `macos.`.

Elsewhere: `macos._1password` (1Password for Safari, `modules/packages/1password/`) and `tailscale` (Tailscale,
`modules/packages/tailscale.nix`) also install App Store apps. The App Store's Tailscale puts no CLI on PATH, so
`tailscale` adds a `tailscale` wrapper for its binary, with fish and zsh completion copied from nixpkgs.
