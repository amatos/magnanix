# TODO

- Revoke the old `github_access_token` on GitHub. Nothing uses it: it wasn't carried over to `amatos/secrets`, and
  its encrypted copy is only left in magnanix's git history (the old `secrets/common.yaml`).
- Delete the nix-secrets `*.enc` files from `amatos/secrets` once every host runs sops-nix and magnanix's `main`
  locks a `secrets` revision with the sops files.
- Remove the `doCheck = false` override on `cargo-llvm-cov` in `modules/packages/languages/rust.nix` (see
  [Rust](languages.md#rust)) once nixpkgs fixes its tests. After updating inputs, check with
  `nix build --no-link --inputs-from . nixpkgs#cargo-llvm-cov` on any host: it builds the unmodified package from
  the pinned nixpkgs, tests included, so success means the override can go. The tests fail on both macOS and
  Linux, so one host is enough.
