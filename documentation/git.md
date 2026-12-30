# Git

The `git` feature (`modules/packages/git.nix`, included by `base`) configures git through Home Manager for every user,
taking `user.name` and `user.email` from the user's [metadata](architecture.md#user-metadata). Besides git itself it
installs the tools below. lazygit and the ones after it come from `den.aspects.git.tools`, which `git` includes; they
don't change git's own configuration.

| Tool                                                         | Use                                                                                                   |
| ------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------- |
| [git-lfs](https://git-lfs.com)                               | large files stored as pointers                                                                        |
| [delta](https://github.com/dandavison/delta)                 | pager for `diff`, `log`, `show`, `blame` and `add -p`, with line numbers (`n`/`N` jump between files) |
| [difftastic](https://difftastic.wilfred.me.uk)               | syntax-aware diffs on demand: `git difftool`                                                          |
| [mergiraf](https://mergiraf.org)                             | syntax-aware merge driver; falls back to line-based merging when unsure                               |
| [lazygit](https://github.com/jesseduffield/lazygit)          | terminal UI for staging, rebasing and history, using delta for diffs                                  |
| [git-absorb](https://github.com/tummychow/git-absorb)        | `git absorb` turns staged changes into `fixup!` commits for the right earlier commits                 |
| [git-extras](https://github.com/tj/git-extras)               | extra subcommands (`git summary`, `git undo`, ...); the zsh plugin adds completions                   |
| [git-filter-repo](https://github.com/newren/git-filter-repo) | rewrites history (drop files, rename paths); the recommended replacement for `git filter-branch`      |
| [gitleaks](https://github.com/gitleaks/gitleaks)             | scans a repository or staged changes for committed secrets                                            |
| [pre-commit](https://pre-commit.com)                         | runs a repository's `.pre-commit-config.yaml` hooks; `pre-commit install` enables them                |

Defaults worth knowing: new repositories start on `main`; `git push` sets the upstream on first push; `fetch`
prunes remote-tracking branches deleted on the remote, but not tags; `rebase` auto-stashes, applies `fixup!`
commits and moves stacked branches (`updateRefs`); `rerere` remembers conflict resolutions; diffs use the histogram
algorithm. `merge.conflictStyle` is `diff3` because mergiraf requires it. Home Manager won't enable delta's and
difftastic's git integrations together, so difftastic is wired up by hand as `diff.tool`. `pull` is left at git's
default.

Tags aren't pruned because `fetch.pruneTags` deletes every local tag the fetched remote doesn't have, including
unpushed tags and tags from another remote. To clean up on demand, run `git fetch --prune --prune-tags`.

`commit.template` opens the editor with a commented-out Conventional Commits reminder (`type(scope): subject`). Git
strips comment lines, so leaving it untouched adds nothing. It doesn't apply to `git commit -m` or to jj.

## Commit signing

Signing is off by default, since a GPG key on a YubiKey isn't available on every host. `den.aspects.git.signing`
signs commits and tags with the user's `meta.gpgKey`. Include it for a user on the hosts where that key is usable,
through the host's `provides.<user>`:

```nix
den.aspects.<host>.provides.<user>.includes = [ den.aspects.git.signing ];
```

To verify other people's signatures, gpg fetches unknown keys on its own (`auto-key-retrieve` in
`modules/packages/gpg.nix`). It uses WKD (the signer's own domain) when the signature names its signer, and
otherwise asks the keyserver, which then learns which keys you check.

## GitHub over SSH only (alberth)

`den.aspects.alberth.git` (`modules/users/alberth/git.nix`, included by `alberth` on every host) makes git reach
GitHub over SSH only. git rewrites these URL prefixes to SSH before it connects (`url.<base>.insteadOf`):

| Rewritten from               | To                      |
| ---------------------------- | ----------------------- |
| `https://github.com/`        | `git@github.com:`       |
| `https://amatos@github.com/` | `git@github.com:`       |
| `git://github.com/`          | `git@github.com:`       |
| `https://gist.github.com/`   | `git@gist.github.com:`  |

Existing HTTPS remotes keep working without edits: `git remote get-url origin` shows the SSH URL git will use.
`insteadOf` only matches the start of a URL, so a form not in the table (another user name before `@github.com`)
isn't rewritten.

It also turns off gh's git credential helper (`programs.gh.gitCredentialHelper`), so git has no HTTPS token for
GitHub to fall back on. gh itself is unaffected: `gh pr`, `gh api` and the rest use gh's own token.

Every fetch needs an SSH key, public repositories included. On hosts with `alberth.github` that is the
`github_ssh_key` file (see [GitHub credentials](#github-credentials-alberth)). Elsewhere, on Macs it is the 1Password agent, which may ask for
approval, and on other hosts it is your forwarded agent, which [ssh.md](ssh.md#agent-forwarding) limits to the
hosts in `ownHosts`, so a fetch outside your SSH session (a timer, another user) fails. Anything else that runs
git as alberth follows the rewrite too, such as `brew update` for third-party taps and cargo git dependencies.
Nix's `github:` flake inputs are fetched as tarballs through GitHub's API, not with git, so they're unaffected.

## Jujutsu

`den.aspects.jujutsu` (`modules/packages/jujutsu.nix`, included by `alberth.dev`) installs
[Jujutsu](https://jj-vcs.github.io/jj/) (`jj`) with the user's name and email from `meta`. Plain `jj` shows the
log oldest-first, with each commit's signature status. `den.aspects.jujutsu.signing` signs the user's own commits
with `meta.gpgKey`; include it next to `git.signing`. On hosts with Kaleidoscope
(`den.aspects.macos.kaleidoscope`), `ksdiff` is jj's diff and merge tool, so `jj diff` opens Kaleidoscope;
`jj diff --git` prints inline.

## GitHub CLI

`den.aspects.github` (`modules/packages/github.nix`, included by `alberth.dev`) installs `gh`. It clones and checks
out over SSH (`git_protocol: ssh`), pages through delta like git does, and adds `gh co` for `gh pr checkout`. The
editor is left unset, so gh uses `$VISUAL` (Zed) or `$EDITOR`. Other users log in once with `gh auth login`.

For alberth, gh's git credential helper is off (see [GitHub over SSH only](#github-over-ssh-only-alberth)). If
gh asks "Authenticate Git with your GitHub credentials?", answer no: `gh auth setup-git` would write the helper
back into `~/.gitconfig`, outside Nix.

### GitHub credentials (alberth)

`den.aspects.alberth.github` (`modules/users/alberth/github.nix`, included by `alberth.dev`) deploys two secrets
from `users/alberth.yaml` in `amatos/secrets`:

- `github_token`, a classic personal access token (PAT). It's exported as `GH_TOKEN` in every login shell.
  gh reads `GH_TOKEN` before its own config, so `gh auth login` isn't needed. gh refuses to run `gh auth login`
  while `GH_TOKEN` is set.
- `github_ssh_key`, an RSA 4096 private key. While it's readable, `~/.ssh/config` turns the agent off for
  `github.com` (`IdentityAgent none`) and uses only this file, so git never asks 1Password. ssh offers an agent's
  keys before any key file, so turning the agent off is the only way to try the file first. If the secret isn't
  decrypted, ssh falls back to the agent.

Each host needs alberth's age key and a place in the `users/alberth.yaml` rule (see [secrets.md](secrets.md)).
A host that declares the secrets fails to build until both keys are in the file.

To create them, in the `~/Developer/secrets` clone on `main`, inside `nix develop`, with a YubiKey plugged in:

1. Create the token at <https://github.com/settings/tokens/new> (Tokens (classic)). Give it the scopes gh asks
   for (`repo`, `read:org`, `gist`, `workflow`) and an expiry date. Copy it.
2. Run `sops users/alberth.yaml`. Replace the sample content with `github_token: <the token>` and save.
3. Make the key in a temporary directory, store it and delete the plain copy:

   ```sh
   tmp=$(mktemp -d)
   ssh-keygen -t rsa -b 4096 -N "" -C "alberth github" -f "$tmp/id_github"
   sops set users/alberth.yaml '["github_ssh_key"]' "$(jq -Rs . < "$tmp/id_github")"
   cat "$tmp/id_github.pub"
   rm -rf "$tmp"
   ```

4. Add the printed public key at <https://github.com/settings/ssh/new> as an authentication key.
5. Commit and push `amatos/secrets`, then run `nix flake update secrets` in magnanix and deploy.

Check with `gh auth status` (it names `GH_TOKEN`) and `ssh -vT git@github.com`, whose `Offering public key`
line should name the `github_ssh_key` file.

To rotate either one, change it with `sops users/alberth.yaml`, then push, update and deploy. Delete the old
token or key on GitHub. A new token reaches `GH_TOKEN` at the next login.

## Tower

`den.aspects.macos.tower` (`modules/packages/tower.nix`, included by magnus) installs [Tower](https://www.git-tower.com)
as a Homebrew cask, since it isn't in nixpkgs. The cask updates itself, and the license comes from git-tower.com.

It also gives Tower Dracula themes, written to `~/Library/Application Support/com.fournova.Tower3/Themes`:

- **Dracula**, the free theme, linked from the Nix store. Tower uses it in dark mode for users without
  `magnanix.draculaPro`.
- **Dracula PRO** and its variants (Alucard, Blade, Buffy, Lincoln, Morbius, Nosferatu, Van Helsing), for users
  with `magnanix.draculaPro`. Dracula PRO is licensed, so its colors never enter this repo or the Nix store:
  each switch reads them from the checkout's `design/palette.md` and writes the theme files, rewriting a file
  only when it changes. Tower uses Dracula PRO in dark mode and Dracula PRO Alucard in light mode. Tower also adds
  itself to `draculaPro.usedBy`, so the checkout is cloned on hosts that run it.

Every theme shares one layout (`mkTheme`), which maps Dracula's color roles onto Tower's fields the way the
[Dracula spec](https://draculatheme.com/spec) does, in JetBrains Mono Nerd Font Mono at 12pt. Change themes there
rather than in Tower's theme editor: the Dracula file is read-only, and the next switch overwrites the PRO files.

> [!NOTE]
> Quit Tower before switching. A running Tower may overwrite the theme settings (`GTUserDefaultsDarkTheme` and
> `GTUserDefaultsLightTheme`) with the values it already has in memory. Before the Dracula PRO checkout exists,
> the PRO themes are skipped with a warning and Tower shows its default theme until the next switch.
