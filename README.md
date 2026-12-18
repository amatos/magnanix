# magnanix

[![CI/CD Build](https://github.com/amatos/magnanix/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/amatos/magnanix/actions/workflows/build.yml)

My nix flake, using the denful pattern for NixOS, nix-darwin, and home-manager, using Determinate Nix.

Configuration is organised with [Den](https://github.com/denful/den), an aspect-oriented Nix framework: a
feature (an _aspect_) is written once and can configure `nixos`, `darwin` and `homeManager` together. Hosts
and users simply pick the aspects they want.

Every `.nix` file starts with a header that names its aspect, the platforms it configures and what it is for,
with notes on anything set differently from the defaults. When something is unclear, read that file's header first.

Documentation is best-effort, and believed to be correct -- however, I write documentation so that future me can
understand what I did when something breaks at 3am. So, adjust salinity as required, and double check the actual docs if
you're _borrowing_ my config. I have started using Claude to keep the documentation more up-to-date, so, fair warning
that claude may hallucinate documenting something that I don't catch.

## Hosts

| Host                                 | Platform                         | Kind       | Channel  | User        | Notes                                                                                                              |
| ------------------------------------ | -------------------------------- | ---------- | -------- | ----------- | ------------------------------------------------------------------------------------------------------------------ |
| `magnus`                             | `aarch64-darwin`                 | nix-darwin | unstable | `alberth`   | runs the darwintron and nixostron VMs; SSH (keys only)                                                             |
| `darwintron`                         | `aarch64-darwin`                 | nix-darwin | unstable | `ephemeral` | [disposable Tart VM](documentation/testing-vms.md#testing-changes-on-darwintron)                                   |
| `nixostron-aarch64`                  | `aarch64-linux`                  | NixOS      | unstable | `ephemeral` | [disposable VM](documentation/testing-vms.md#testing-changes-on-nixostron) under Tart on magnus                    |
| `nixostron-x86_64`                   | `x86_64-linux`                   | NixOS      | unstable | `ephemeral` | [disposable VM](documentation/testing-vms.md#testing-changes-on-nixostron) under QEMU on muninn                    |
| `nixostron-stable-aarch64`           | `aarch64-linux`                  | NixOS      | stable   | `ephemeral` | nixostron-aarch64 on the stable release (`nixostron-vm test <ref> --stable`)                                       |
| `nixostron-stable-x86_64`            | `x86_64-linux`                   | NixOS      | stable   | `ephemeral` | nixostron-x86_64 on the stable release (`nixostron-vm test <ref> --stable`)                                        |
| `muninn`                             | `x86_64-linux`                   | NixOS      | stable   | `alberth`   | headless server: SSH (keys only), UEFI, Attic cache, SMTP relay, NTP server; runs the nixostron VM                 |
| `huginn`                             | `x86_64-linux`                   | NixOS      | stable   | `alberth`   | [muninn's secondary](documentation/huginn.md): second Attic cache, SMTP relay, NTP server and builder; disko       |
| `fortuna`                            | `x86_64-linux`                   | NixOS      | unstable | `alberth`   | AMD desktop: KDE Plasma 6, LUKS + btrfs via disko, SSH (keys only); second drive reserved for Windows              |
| `tenabrae`                           | `aarch64-linux`                  | NixOS      | stable   | `alberth`   | [Raspberry Pi Zero 2 W](documentation/tenabrae.md): Pi-hole with Quad9 over DoT, Wi-Fi, Tailscale, SSH (keys only) |
| `minixos-x86_64` / `minixos-aarch64` | `x86_64-linux` / `aarch64-linux` | NixOS      | stable   | `alberth`   | [nixos-anywhere install target](documentation/minixos.md): btrfs, SSH (keys only); replaced by a real host config  |

A host's name must match `scutil --get LocalHostName` (macOS) or `hostname` (NixOS), so that `darwin-rebuild` /
`nixos-rebuild` can find it. `base` sets the OS hostname from `den.hosts.<system>.<host>.hostName`, which defaults
to the host's name. The four `nixostron-*` hosts are the exception: one per architecture and channel, all with
`hostName = "nixostron"` and all configured by `den.aspects.nixostron`. A macOS host also sets its display name in
its `darwin` block, as `magnus` does with `networking.computerName = "Magnus"`. OS options like `networking` only
work inside a `darwin` or `nixos` block; at the top level of a host file they are flake-parts options and fail.

**Channel:** desktops and the default test VMs track nixpkgs unstable; servers track the stable NixOS release
(`channel = "stable"` on the host; see [Channel versions](documentation/architecture.md#channel-versions)).

## Layout

```text
flake.nix          GENERATED by flake-file (`nix run .#write-flake`); do not edit
modules/den/       the framework and what every host shares (base, Determinate Nix, sops-nix, Homebrew, Home Manager)
modules/flake/     the flake's outputs: configurations, nh wrappers, checks, dev shell, formatter
modules/packages/  opt-in aspects (features) that hosts, users or `base` include
modules/hosts/     one directory per host, plus templates/ for new hosts and virtual/ for the test VMs
modules/users/     one directory per user, plus a template for new users
pkgs/              the test VM scripts, the UniFi HE tunnel files and locally packaged software
secrets/           the old sops-encrypted secrets, unused (secrets now live in amatos/secrets)
documentation/     everything that doesn't fit in this README
```

## Quick start

```sh
nix develop --command apply-configuration   # switch this machine to the flake
deploy-magnanix                             # pull main in ~/Developer/magnanix and switch (after CI passes)
```

## Documentation

| Topic                                                             | What's in it                                                                                                                                                                                                                                                                                             |
| ----------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- -----------|
| [Architecture](documentation/architecture.md)                     | layout, how aspects are included, user metadata, Determinate settings, inputs, formatting                                                                                                                                                                                                                |
| [Applying and updating](documentation/applying.md)                | applying the configuration, deploy-magnanix, weekly input updates, direnv                                                                                                                                                                                                                                |
| [Scripts](documentation/scripts.md)                               | alberth's scripts in `~/.local/bin`: what each one does                                                                                                                                                                                                                                                  |
| [Testing scripts](documentation/testing-scripts.md)               | `test-scripts`: shellcheck, bats, zsh -n, Python unittest and ruff for the scripts                                                                                                                                                                                                                       |
| [Adding hosts and users](documentation/adding-hosts-and-users.md) | step-by-step for a new machine or account                                                                                                                                                                                                                                                                |
| [Secrets](documentation/secrets.md)                               | sops and sops-nix, amatos/secrets, YubiKeys, how secrets are wired, login passwords                                                                                                                                                                                                                      |
| [Binary cache](documentation/binary-cache.md)                     | the Attic server, pulling from it, pushing to it, browsing its contents and size                                                                                                                                                                                                                         |
| [Remote builders](documentation/remote-builders.md)               | magnus building Linux (x86_64, aarch64 under QEMU) on fortuna and muninn                                                                                                                                                                                                                                 |
| [Mail](documentation/mail.md)                                     | outgoing mail through the SMTP relay, the `mail` command for scripts, and the relay itself                                                                                                                                                                                                               |
| [NTP](documentation/ntp.md)                                       | network time from muninn's NTP server on the LAN and tailnet, and the server itself                                                                                                                                                                                                                      |
| [Rex server](documentation/rex-server.md)                         | the per-user Rex server on Linux hosts, from Rex's upstream flake                                                                                                                                                                                                                                        |
| [Thunderbird](documentation/thunderbird.md)                       | alberth's Fastmail mail, calendars and contacts, YubiKey OpenPGP, maildir, add-ons                                                                                                                                                                                                                       |
| [TLS certificates](documentation/tls-certificates.md)             | Let's Encrypt through certbot and LuaDNS                                                                                                                                                                                                                                                                 |
| [tenabrae](documentation/tenabrae.md)                             | the Pi-hole on a Raspberry Pi Zero 2 W: SD image install, deploying, secrets                                                                                                                                                                                                                             |
| [huginn](documentation/huginn.md)                                 | muninn's secondary: how the fleet fails over to it, its cache, secrets, reinstalling                                                                                                                                                                                                                     |
| [UniFi HE tunnel](documentation/unifi-he-tunnel.md)               | the Hurricane Electric IPv6 tunnel on the UniFi router: `unifi-he-tunnel`, credentials, firewall                                                                                                                                                                                                         |
| [minixos](documentation/minixos.md)                               | installing NixOS on an existing Linux machine over SSH with nixos-anywhere, then making it a magnanix host                                                                                                                                                                                               |
| [Test VMs](documentation/testing-vms.md)                          | darwintron and nixostron: testing a branch before it lands                                                                                                                                                                                                                                               |
| [Continuous Integration](documentation/ci.md)                     | the build workflow, runners, cache access                                                                                                                                                                                                                                                                |
| [macOS](documentation/macos.md)                                   | System Settings, software updates, the application firewall, the Dock, mouse buttons, Creative Cloud, AlDente, Alfred, AutoMounter Helper, BetterDisplay, BetterZip, Black Ink, Default Folder X, Firelink, Harbor, Lingon Pro, Little Snitch, OrbStack's volume, Transmission, WhatsApp, App Store apps |
| [Game streaming](documentation/game-streaming.md)                 | Sunshine and Steam (Big Picture or desktop) headless on fortuna, Moonlight on magnus                                                                                                                                                                                                                     |
| [Gaming](documentation/gaming.md)                                 | the gaming bundle: Steam (Remote Play, Proton-GE), GameMode, Lutris, MangoHud, Wine (WoW64), WowUp                                                                                                                                                                                                       |
| [OpenDeck](documentation/opendeck.md)                             | Stream Deck software on fortuna, from the community opendeck-nix flake                                                                                                                                                                                                                                   |
| [Fonts](documentation/fonts.md)                                   | where fonts come from                                                                                                                                                                                                                                                                                    |
| [Shells](documentation/shells.md)                                 | zsh, fish, bash, Nushell, Starship, aliases and functions, login shell, pager                                                                                                                                                                                                                            |
| [Ghostty](documentation/ghostty.md)                               | the terminal: theme, copy on select, middle-click paste, starting directory, terminfo                                                                                                                                                                                                                    |
| [Espanso](documentation/espanso.md)                               | the text expander: public, personal-repo and encrypted matches                                                                                                                                                                                                                                           |
| [Neovim](documentation/neovim.md)                                 | LazyVim from Nix, EDITOR/VISUAL, theme                                                                                                                                                                                                                                                                   |
| [Git](documentation/git.md)                                       | git defaults and tools, commit signing, Tower                                                                                                                                                                                                                                                            |
| [SSH](documentation/ssh.md)                                       | alberth's SSH client hosts, the 1Password SSH agent and the SSH server's settings                                                                                                                                                                                                                        |
| [AI tools](documentation/claude-code.md)                          | Claude Code and Delta, configured by the ai-config flake                                                                                                                                                                                                                                                 |
| [Fastfetch](documentation/fastfetch.md)                           | the login banner and its wrapper                                                                                                                                                                                                                                                                         |
| [Languages](documentation/languages.md)                           | Python, Ruby, Rust and the other language toolchains                                                                                                                                                                                                                                                     |
| [TODO](documentation/todo.md)                                     | open work                                                                                                                                                                                                                                                                                                |

Planning notes: [CICD_PLAN.md](documentation/CICD_PLAN.md), [TAILSCALE_SETUP.md](documentation/TAILSCALE_SETUP.md).

## Credits

These are adapted from jpe-nix/nix-darwin:

- the macOS application firewall (`modules/packages/firewall.nix`, from its `modules/darwin/application-firewall.nix`);
  see [Application firewall](documentation/macos.md#application-firewall)
- the App Store update settings (`modules/packages/darwin/softwareUpdate.nix`, from `modules/darwin/app-updates.nix`);
  see [Software updates](documentation/macos.md#software-updates)
- the extra SSH server settings (`modules/packages/openssh.nix`, from `modules/darwin/ssh-hardening.nix`); see
  [SSH server](documentation/ssh.md#ssh-server)
- the statix and deadnix checks (`statix.toml`, `modules/flake/outputs.nix`); see
  [Linting](documentation/architecture.md#linting)

## License

See [LICENSE](LICENSE).
