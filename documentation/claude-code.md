# AI tools (Claude Code, Delta, T3 Code)

Claude Code and Zed's Delta are configured by a separate flake,
[`github:amatos/ai-config`](https://github.com/amatos/ai-config), which exports a Home Manager module. magnanix only
wires it in, in `modules/packages/ai.nix`:

- `den.aspects.claude` imports the module, sets `ai.claude.enable`, allows the unfree `claude-code` and
  `claude-usage-tracker` packages, and adds the `claude` and `claudebar` casks on macOS.
- `den.aspects.delta` sets `ai.delta.enable`: the `zed-delta` cask on macOS, and on Linux the package from
  `github:zed-industries/delta-nix`, which ai-config installs as `zed-delta` (its `delta` would clash with git's
  delta pager).

magnus and fortuna include both aspects. `alberth` gets them through `den.batteries.host-aspects`. On fortuna, only
the Home Manager parts apply. The casks are macOS-only. The host templates include only `den.aspects.delta`.

## T3 Code

`den.aspects.t3code` (`modules/packages/t3code.nix`), included by magnus and fortuna, installs
[T3 Code](https://t3.codes/), a desktop and web GUI for coding agents. ai-config doesn't configure it. It drives agents
that are already installed and signed in, such as Claude Code from `den.aspects.claude`; enable them in the app under
Settings → Providers.

- macOS: the `t3-code` Homebrew cask, in `/Applications` as "T3 Code (Beta)". It updates itself (the cask is
  `auto_updates`; each switch leaves it alone).
- NixOS: `t3code` from the `nixpkgs-master` input, because `nixpkgs-unstable` was still on 0.1.8, without a fix for
  loading native modules on Linux. Once it has 0.1.17 or later, drop the input and use `pkgs.t3code`. `t3code-desktop`
  starts the app and `t3` the server. Updates come with the input, so don't use the in-app updater.

> [!NOTE]
> On macOS, removing the aspect zaps the cask (`onActivation.cleanup = "zap"`), which moves T3 Code's application
> data, preferences and caches to the Trash.

## Changing the config

The agents, slash commands and global rules are plain Markdown in ai-config's `content/` directory. The module's options
and settings.json defaults are in its `modules/home-manager/` and documented in its README. Edit them there, push, then
run `nix flake update ai-config` here.

To try changes before pushing:

```sh
darwin-rebuild switch --flake . --override-input ai-config path:$HOME/Developer/ai-config
```

## settings.json

`~/.claude/settings.json` stays writable, because Claude Code writes to it at runtime (`/config`, "always allow"
permissions, plugins). Home Manager's `programs.claude-code.mutableSettings` deep-merges the Nix settings into it on
every switch: Nix wins on the keys it sets, other keys are kept, and a file that isn't valid JSON fails the switch
rather than being overwritten. The defaults set `attribution` to empty strings, which stops Claude Code adding a
`Co-Authored-By` trailer to commits and a "Generated with Claude Code" line to pull requests. There's no user-level
`settings.local.json`; that file only works per project, in `<repo>/.claude/`.

## Plugins

ai-config installs the [ponytail](https://github.com/DietrichGebert/ponytail) plugin through Home Manager's
`programs.claude-code.plugins`, pinned to a release. To update it, change the tag and hash in ai-config's
`modules/home-manager/claude.nix`, push, then run `nix flake update ai-config` here.

An earlier version enabled ponytail from its GitHub marketplace. ai-config now sets that copy to `false` in
settings.json's `enabledPlugins`, so it doesn't load twice. Plugins added through `/plugin` survive a switch.
