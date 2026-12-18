# User:      alberth (den.aspects.alberth.github)
# Platforms: home-manager
# Purpose:   alberth's GitHub credentials from sops: a token for gh (GH_TOKEN)
#            and an RSA 4096 SSH key on disk for git, so neither needs
#            `gh auth login` or a forwarded agent.
#
# Notes:
# - Included by alberth.dev, so only hosts with gh get them. Each host also
#   needs alberth's age key (~/.config/sops-nix/key.txt) and a place in
#   users/alberth.yaml's rule in amatos/secrets' .sops.yaml.
# - Both secrets live in users/alberth.yaml: `github_token` (a classic PAT with
#   gh's default scopes: repo, read:org, gist, workflow) and `github_ssh_key`
#   (an OpenSSH private key without a passphrase). See documentation/git.md.
# - GH_TOKEN goes in hm-session-vars.sh (home.sessionVariablesExtra), which
#   zsh, bash, fish and nushell all load once per login. A rotated token takes
#   effect in the next login shell.
# - gh reads GH_TOKEN before its own config, so `gh auth login` isn't needed
#   and refuses to run while it's set.
# - The key is added to github.com's entry in ~/.ssh/config. Where an agent is
#   available (1Password, or one forwarded over SSH), ssh offers its keys first
#   and uses the file when none of them is accepted.
{
  den.aspects.alberth.github.homeManager =
    { config, lib, ... }:
    let
      tokenPath = lib.escapeShellArg config.sops.secrets.github_token.path;
    in
    {
      sops.secrets = {
        github_token = { };
        github_ssh_key = { };
      };

      home.sessionVariablesExtra = ''
        if [ -r ${tokenPath} ]; then
          export GH_TOKEN="$(cat ${tokenPath})"
        fi
      '';

      programs.ssh.settings."github.com".IdentityFile = config.sops.secrets.github_ssh_key.path;
    };
}
