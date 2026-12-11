# Scripts

`alberth`'s scripts live in `modules/users/alberth/scripts/`. The `alberth.scripts` aspect
(`modules/users/alberth/scripts.nix`) installs them into `~/.local/bin` and puts that directory on `PATH`. Home
Manager's zsh sets `PATH` in `.zshenv`, so the scripts also run over non-interactive SSH (`ssh host cmd`). To add a
script, put it in the directory, add a `home.file` entry for it in `scripts.nix`, and add tests beside it (see
[Testing scripts](testing-scripts.md)).

`deploy-magnanix` is installed in `~/.local/bin` as well, but it is built in Nix
(`modules/users/alberth/deploy-magnanix.nix`); see [Applying and updating](applying.md).

| Script                | What it does                                                                         |
| --------------------- | ------------------------------------------------------------------------------------ |
| `build-tenabrae`      | builds tenabrae's system or SD image and prints the store path                       |
| `control-dock.sh`     | turns Dock autohide on or off (macOS)                                                |
| `dollar.sh`, `$`      | runs its arguments, so a pasted `$ cmd` works                                        |
| `extract.sh`          | extracts an archive, or mounts a disk image, based on its extension                  |
| `fixdate.py`          | resets bogus Finder "Date Added" times on APFS (macOS)                               |
| `switch-yubikey`      | points gpg's key stubs at the YubiKey that is plugged in now                         |
| `update-all-magnanix` | runs `deploy-magnanix` on every host: muninn, then huginn, then the rest in parallel |
| `velja-open.sh`       | `open "$@"`, for the Velja browser picker (macOS)                                    |
| `yubi-disable`        | turns off the OpenPGP USB interface of YubiKey 32146072, which lives in magnus       |
| `yubi-enable`         | turns that interface back on and has gpg relearn the card                            |

## build-tenabrae

`build-tenabrae [--sd-image] [flake] [-- nix-build-options...]` builds tenabrae's system, which tenabrae is too small
to evaluate itself, and prints its store path on stdout (progress goes to stderr). On magnus the build goes to the
[remote builders](remote-builders.md), which push it to Attic for tenabrae to download.

- **Flake:** the current directory if it has a `flake.nix`, else `~/Developer/magnanix`. `github:amatos/magnanix`
  builds `main` as pushed.
- **`--sd-image`:** builds the flashable SD image instead of the system.
- **After `--`:** options for `nix build`, such as `-- --max-jobs 0` to only fetch CI's build from the cache.

`path=$(build-tenabrae)` captures the path to switch tenabrae to; see
[tenabrae](tenabrae.md#deploying-a-change).

## control-dock.sh

`control-dock.sh -h` hides the Dock (turns autohide on); `control-dock.sh -s` shows it (turns autohide off). It
changes the setting through System Events with `osascript`, so it only works on macOS. With no option, or an
unknown one, it prints its usage and exits 1.

## dollar.sh

Runs its arguments as a command, after printing a short reminder to stop pasting commands. It is also installed as
`~/.local/bin/$`, so a pasted `$ somecommand` runs `somecommand` instead of failing with `$: command not found`.

This works in bash and zsh. It is a file on `PATH` rather than a shell alias because bash doesn't allow `$` in an
alias name. fish and Nushell treat a leading `$` as the start of a variable, so `$ somecommand` is a syntax error
there.

## extract.sh

`extract.sh <file>` picks a tool by the file's extension and unpacks the file into the current directory:

| Extension           | Tool                                       |
| ------------------- | ------------------------------------------ |
| `.tar.bz2`, `.tbz2` | `tar -jxvf`                                |
| `.tar.gz`, `.tgz`   | `tar -zxvf`                                |
| `.tar`              | `tar -xvf`                                 |
| `.bz2`              | `bunzip2`                                  |
| `.gz`               | `gunzip`                                   |
| `.zip`, `.ZIP`      | `unzip`                                    |
| `.rar`              | `unrar x`                                  |
| `.Z`                | `uncompress`                               |
| `.pax`, `.pax.Z`    | `pax -r` (after `uncompress` for `.pax.Z`) |
| `.dmg`              | `hdiutil mount` (macOS)                    |

It exits 1 with an error if it gets no file or more than one, if the file doesn't exist, or if it doesn't know the
extension. `bunzip2`, `gunzip` and `uncompress` replace the compressed file with the uncompressed one.

## fixdate.py

`fixdate.py [--apply] [options] <path>...` finds items whose Finder "Date Added" is before `--cutoff` (default
1990-01-01, local time) and resets it to the item's download date, else its creation time, else its modification
time, whichever is first to be plausible. Contents, modification times and code signatures are left alone. It only
runs on macOS.

- **Dry run by default:** `--apply` writes the changes.
- **`--bad-date YYYY-MM-DD`:** also treats a Date Added on that local day as bogus, and rejects replacements on it.
  Repeatable.
- **Packages:** `.app` bundles and other packages count as one item; `--into-packages` scans inside them.
- **Volumes:** it stays on each path's volume unless given `--cross-filesystems`.
- **`-q`:** prints only errors and the summary.

Use `sudo` for items you don't own, such as most of `/Applications`; items still denied under sudo are SIP-protected.
It exits 1 if any item couldn't be read or changed. `sudo` runs it with `/usr/bin/python3`, so it must stay
compatible with Python 3.9.

## switch-yubikey

Both YubiKeys hold the same GPG keys, but gpg's key stubs point at only one card, so gpg asks for that card even
when the other one is plugged in. `switch-yubikey` asks you to insert the key you want to use, waits for Enter, and
runs `gpg-connect-agent "scd serialno" "learn --force" /bye`, which points the stubs at the inserted card. The
comment at the top of the script describes how the keys were copied to both YubiKeys.

## update-all-magnanix

Deploys the whole fleet, muninn and then huginn first (one at a time, so one of the two is always up), then the
rest in parallel: it runs `deploy-magnanix` on fortuna, huginn, magnus and muninn, and builds tenabrae
(which can't evaluate the flake itself) on the machine it runs on, pushes it to both Attic caches (succeeding if
either push does), and switches it over SSH. Every real host
belongs in its `default_hosts`, which is every host in `modules/hosts` except the test VMs (darwintron, nixostron),
minixos and CI's ephemeral machines; its tests check this. See [Applying and updating](applying.md) for how it reaches each
host and how it reports failures.

## velja-open.sh

Runs `open "$@"`. It is meant for Velja, the macOS browser picker installed by the `macos.velja` aspect
(`modules/packages/appstore/velja.nix`, included on magnus). Velja's own settings aren't managed in this repo.

## yubi-enable and yubi-disable

YubiKey 32146072 lives permanently in magnus. These two scripts turn its OpenPGP USB interface off and back on,
without unplugging the key:

- `yubi-disable` runs `ykman -d 32146072 config usb -d openpgp -f`, which turns the interface off, and prints
  `OpenPGP interface of YubiKey 32146072 disabled`.
- `yubi-enable` runs `ykman -d 32146072 config usb -e openpgp -f`, which turns it back on, and prints
  `OpenPGP interface of YubiKey 32146072 enabled`. Then it runs
  `gpg-connect-agent "scd serialno" "learn --force" /bye`, like `switch-yubikey`, so gpg's key stubs point at
  this key again.

Both take `ykman` from `PATH`; the `cli.yubikey` aspect installs it. Without it they exit 1 with
`ykman not found`. If `ykman` fails (for example, the key isn't plugged in), they exit 1 with
`ykman failed to enable OpenPGP` or `ykman failed to disable OpenPGP`, and `yubi-enable` skips the gpg step.
