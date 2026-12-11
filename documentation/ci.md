# Continuous Integration

magnanix uses [GitHub Actions](https://docs.github.com/en/actions) to check every change cheaply, build every host
when it matters, and cache the results in muninn's Attic binary cache server.

## The build.yml workflow

[`.github/workflows/build.yml`](../.github/workflows/build.yml) has two tiers.

**Evaluate** runs on every pull request and every push to `main`. It needs no secrets and builds nothing:

- `nixfmt --check` on every tracked `.nix` file
- `checks.x86_64-linux.check-flake-file` (`flake.nix` matches what `nix run .#write-flake` generates)
- `checks.x86_64-linux.statix` and `checks.x86_64-linux.deadnix` (see [Linting](architecture.md#linting))
- evaluates every host's system derivation: NixOS hosts on `ubuntu-latest`, nix-darwin hosts on `macos-26`. The
  host lists come from the flake, so a new host is covered without editing the workflow.

The nix-darwin hosts are evaluated on macOS because `magnus` (like `fortuna`) imports from a derivation, the
zen-browser presets, and that derivation has to be built on the host's own system.

**Build** runs after evaluation passes, but only for:

- pushes to `main` (every merged PR), so the cache is warm before you deploy
- the weekly `update-flake-lock` PR
- a PR labelled `ci:build`; adding the label starts a build, and later pushes to the PR keep building
- a manual run from the Actions tab (`workflow_dispatch`)

It builds and pushes to the cache:

- **aarch64-darwin:** `magnus` and `darwintron`
- **x86_64-linux:** `muninn`, `fortuna`, `huginn`, `nixostron-x86_64` and `nixostron-stable-x86_64`
- **aarch64-linux:** `nixostron-aarch64`, `nixostron-stable-aarch64` and `tenabrae`

A manual run with **tenabrae-sd-image** ticked also builds tenabrae's flashable SD image and pushes it to the
cache. It's off by default, because the image holds the whole closure. See [tenabrae](tenabrae.md).

Each build job sets up the cache with the shared [`attic-cache`](../.github/actions/attic-cache/action.yml) composite
action:

1. Joins the Tailscale network via **Workload Identity Federation** (ephemeral GitHub OIDC token)
2. Picks the first home server whose Attic server answers on port 8080: muninn, or huginn when muninn doesn't
   and the `ATTIC_TOKEN_HUGINN` secret is set
3. Authenticates to that cache with its scoped CI token
4. Configures Nix to use the cache as a substituter

then builds its hosts and runs `attic push` on the results, even when a later build fails.

The cache is optional. If neither server can be reached when the job starts, the action fails with a warning, the job
carries on without the cache (substituting from cache.nixos.org and building the rest on the runner) and skips the
push. If the server goes away mid-build, as it does while it is itself being switched, every
`nix build` runs with `--fallback`, so Nix builds the paths it can no longer download instead of failing. Either way
the job is slower but still passes.

Pushes to `main` that only touch Markdown, `documentation/` or `LICENSE` don't run the workflow. PRs always run
it, because the ruleset on `main` requires the evaluate and build checks before merging. On a PR that only touches
those files, a quick `changes` job skips every other job, and GitHub counts a skipped required check as passing,
so the PR can merge (or auto-merge) without waiting on any runners.

Every run evaluates, including one started by adding a label. GitHub uses the latest run's results for the
required checks, so a run that skipped evaluation would turn a failed check into a passing one.

PRs from forks get no secrets, so only the evaluate tier works for them.

## Auto-merge

[`.github/workflows/auto-merge.yml`](../.github/workflows/auto-merge.yml) turns on auto-merge (merge commit) when
amatos opens a PR from a branch in this repo, or marks a draft ready for review. The PR then merges on its own once
the checks that the ruleset on `main` requires have passed.

It skips:

- drafts
- the weekly `update-flake-lock` PR, which needs `darwintron-vm test update-flake-lock` on magnus first
- PRs labelled `no-automerge`. Adding the label turns auto-merge off, and removing it turns it back on (or merges
  straight away if the checks have already passed).

It uses the `GH_TOKEN_FOR_UPDATES` secret rather than `GITHUB_TOKEN`. A merge made through `GITHUB_TOKEN` doesn't
trigger other workflows, so the push-to-`main` build would never run and the cache wouldn't be warmed.

Because the ruleset requires branches to be up to date, a PR whose base has moved won't merge until it's updated
(**Update branch** on the PR, or `gh pr update-branch`). Its checks then run again.

## Runners

All runners are GitHub-hosted (no self-hosted infrastructure):

| Platform       | Runner             | Used for                                          |
| -------------- | ------------------ | ------------------------------------------------- |
| aarch64-darwin | `macos-26`         | evaluating and building darwin hosts              |
| x86_64-linux   | `ubuntu-latest`    | evaluate tier checks; building x86_64 NixOS hosts |
| aarch64-linux  | `ubuntu-24.04-arm` | building aarch64 NixOS hosts                      |

Hosted runners are free for public repositories. On a private one, macOS minutes count 10x against the free
allowance, which is why ordinary PRs only evaluate.

## Cache security

- **Ephemeral tokens:** GitHub's OIDC token is valid only ~5 minutes per workflow run and cannot be reused.
- **Scoped network access:** Tailscale ACL restricts `tag:ci` to `muninn.ts.matos.cc:8080` and
  `huginn.ts.matos.cc:8080` only.
- **Scoped Attic token:** CI token can only pull and push to the `magnanix` cache, with 1-year TTL.

## Setup & troubleshooting

See [TAILSCALE_SETUP.md](TAILSCALE_SETUP.md) for detailed instructions on enabling GitHub Actions to access the cache. The setup requires:

- A Tailscale OIDC credential (subject wildcard: `repo:amatos:367718/magnanix@1435869087:*`)
- Three GitHub Action secrets: `TS_OAUTH_CLIENT_ID`, `TS_AUDIENCE`, `ATTIC_TOKEN` (muninn's cache), and
  optionally `ATTIC_TOKEN_HUGINN` (huginn's cache, the fallback)
- A grant allowing `tag:ci` to reach muninn's and huginn's Tailscale addresses on `tcp:8080` (kept in [`documentation/tailscale-policy/acl.hujson`](tailscale-policy/acl.hujson))

Don't add a top-level directory named `tailscale/`. On macOS runners, `tailscale/github-action` builds Tailscale from
source by cloning it into `./tailscale` inside the checkout, and the darwin job fails with "destination path
'tailscale' already exists" if that path is taken.

On macOS, the `attic-cache` action also resets the runner's DNS right after joining the tailnet. There, Tailscale's
action points system DNS at MagicDNS (`100.100.100.100`), which fails to resolve public names on hosted runners
([tailscale/github-action#315](https://github.com/tailscale/github-action/issues/315)). That's safe because
`muninn.ts.matos.cc` and `huginn.ts.matos.cc` are in public DNS, so CI doesn't need MagicDNS to find them.
