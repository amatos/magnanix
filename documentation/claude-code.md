# AI tools (Claude Code, Delta)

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
